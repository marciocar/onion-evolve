"""Esteira de merge (RFC-0006 D16, F11.1): lote proposto → aprovado pelo maestro → um PR por vez.

Por PR do master, em ordem:
1. confere no GitHub: aberto, commit igual ao APROVADO, sem conflito, nenhum check falhando
   (PR do master sem check nenhum é comum: o portão real é o pre-pr);
2. `gh pr merge --merge --match-head-commit <sha aprovado>`, e a gêmea da develop logo depois (decisão
   do maestro: não espera a pipeline);
3. manda à sessão dona "[Pódio · esteira]": acompanhar a pipeline de produção, finalizar (task, aviso a
   quem pediu, worktree e branch, /meta:diary) e responder com o marcador `ESTEIRA OK #N` ou
   `ESTEIRA FALHOU #N: …`;
4. lê o marcador: OK → encerra a sessão e passa ao próximo; FALHOU → para a esteira inteira.
Qualquer surpresa (commit mudou, conflito, check vermelho, merge recusado, sessão sumiu) PARA tudo.
A pipeline não tem prazo (decisão do maestro): só o marcador de falha para.

Quem faz o merge é o servidor do Pódio, por um ato aprovado pelo maestro preso ao commit, e não uma
sessão: a guarda de merge do repositório segue vetando merge digitado por modelo.
"""
from __future__ import annotations

import json
import os
import re
import functools
import subprocess
import threading
import time
from pathlib import Path

STATE_NAME = "esteira.json"
DELEGATION_NAME = "esteira-delegacao.json"
# Checks que o maestro declarou só aviso (ex.: um scanner de segredos que falha por problema de conta, não por segredo, 2026-11-28): falham sem parar a
# esteira. Formato: {"checks": {"<nome do check>": "<porquê>"}}. Lido a cada consulta, vale sem reiniciar o Pódio.
ADVISORY_NAME = "esteira-avisos.json"
# Só o merge nestas bases dispara a pipeline de produção. PR na develop (a gêmea sozinha, por exemplo) não precisa
# de sessão acompanhando: medido em 2026-11-28, uma gêmea entrou sozinha depois do conserto do check que falhava, a
# sessão dona já tinha sido encerrada pela esteira (no #2155), e a esteira parou esperando um relatório que
# nunca viria, cancelando a delegação do maestro.
PROD_BASES = {"master", "main"}
UNKNOWN_RETRIES = 6  # o GitHub responde mergeable=UNKNOWN até calcular; pergunta de novo a cada volta
BAD_CHECKS = {"FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"}
VIEW_FIELDS = "number,title,state,baseRefName,headRefOid,mergeable,statusCheckRollup,url"


class EsteiraError(Exception):
    pass


class Gh:
    """O `gh` no repositório atendido. `exec_fn` troca o processo nos testes."""

    def __init__(self, repo: Path, exec_fn=None):
        self.repo = Path(repo)
        self.exec = exec_fn or (lambda argv: subprocess.run(argv, cwd=self.repo, capture_output=True, text=True,
                                                            timeout=90, check=False))

    def view(self, pr: int) -> dict:
        r = self.exec(["gh", "pr", "view", str(int(pr)), "--json", VIEW_FIELDS])
        if r.returncode != 0:
            raise EsteiraError(f"não consegui ler o PR #{pr}: {(r.stderr or r.stdout or '').strip()[:200]}")
        return json.loads(r.stdout)

    def open_on(self, base: str) -> list[dict]:
        r = self.exec(["gh", "pr", "list", "--base", base, "--state", "open", "--limit", "100", "--json", VIEW_FIELDS])
        if r.returncode != 0:
            raise EsteiraError(f"não consegui listar os PRs da {base}: {(r.stderr or r.stdout or '').strip()[:200]}")
        return json.loads(r.stdout)

    def merge(self, pr: int, sha: str) -> None:
        r = self.exec(["gh", "pr", "merge", str(int(pr)), "--merge", "--match-head-commit", sha])
        if r.returncode != 0:
            raise EsteiraError(f"o GitHub recusou o merge do #{pr}: {(r.stderr or r.stdout or '').strip()[:300]}")


def failing_checks(view: dict, advisory=()) -> list[str]:
    out = []
    for c in view.get("statusCheckRollup") or []:
        if (c.get("name") or c.get("context")) in advisory:
            continue
        verdict = (c.get("conclusion") or c.get("state") or "").upper()
        if verdict in BAD_CHECKS:
            out.append(f"{c.get('name') or c.get('context')}={verdict}")
    return out


def pending_checks(view: dict) -> list[str]:
    return [str(c.get("name") or c.get("context")) for c in view.get("statusCheckRollup") or []
            if (c.get("status") or "").upper() in ("QUEUED", "IN_PROGRESS", "PENDING")
            or (c.get("state") or "").upper() == "PENDING"]


def marker(pr: int, text: str) -> tuple[str, str] | None:
    """O marcador vale só numa LINHA PRÓPRIA (a última que o tiver). Citado no meio de uma frase ("quando
    terminar respondo ESTEIRA OK #N") não conta: encerraria a sessão com a pipeline ainda rodando."""
    found = re.findall(rf"^\s*[`*]*ESTEIRA\s+(OK|FALHOU)\s+#{int(pr)}\b[`*]*[:\s]*(.*)$", text or "", re.M)
    return (found[-1][0], found[-1][1].strip()[:400]) if found else None


def _locked(fn):
    """A thread da esteira (tick) e a do HTTP (aprovar, cancelar, propor, delegar) mexem no mesmo lote:
    sem a trava, um cancelar respondido no meio de um tick deixava o merge acontecer depois dele."""
    @functools.wraps(fn)
    def wrap(self, *a, **kw):
        with self.lock:
            return fn(self, *a, **kw)
    return wrap


def instruction(item: dict) -> str:
    twin = f" e a gêmea #{item['twin']['pr']} na develop" if item.get("twin") else ""
    n = item["pr"]
    return (f"[Pódio · esteira] O maestro aprovou o lote e o Pódio mergeou o seu PR #{n} no {item['base']} "
            f"(commit {item['sha'][:7]}){twin}. Agora, nesta ordem: "
            f"1) acompanhe a pipeline de produção até o fim; "
            f"2) se ela passar, faça as finalizações: atualize a task (status seguinte e um comentário com o PR, o "
            f"commit e o deploy), avise quem pediu a task, remova a worktree e a branch local desta task e rode o "
            f"/meta:diary; 3) termine com a linha exata `ESTEIRA OK #{n}`. "
            f"Se a pipeline falhar, não tente consertar: responda `ESTEIRA FALHOU #{n}: <estágio e motivo>`.")


class Esteira:
    def __init__(self, state_dir: Path, gh: Gh):
        self.path = Path(state_dir) / STATE_NAME
        self.dpath = Path(state_dir) / DELEGATION_NAME
        self.apath = Path(state_dir) / ADVISORY_NAME
        self.gh = gh
        self.lock = threading.RLock()
        self.batch = self._load()
        try:
            self.delegation = json.loads(self.dpath.read_text())
        except (OSError, ValueError):
            self.delegation = None

    def _load(self) -> dict | None:
        try:
            b = json.loads(self.path.read_text())
            return b if isinstance(b, dict) else None
        except (OSError, ValueError):
            return None

    def _save(self) -> None:
        tmp = self.path.with_suffix(".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump(self.batch, f, ensure_ascii=False)
        os.replace(tmp, self.path)

    def view(self) -> dict | None:
        return self.batch

    def advisory(self) -> dict:
        """Checks só-aviso declarados pelo maestro; arquivo ausente ou inválido = nenhum."""
        try:
            checks = json.loads(self.apath.read_text()).get("checks")
            return checks if isinstance(checks, dict) else {}
        except (OSError, ValueError, AttributeError):
            return {}

    @_locked
    def set_advisory(self, name: str, why: str = "", remove: bool = False) -> dict:
        """Só o maestro (o servidor confere o ator). Nome vazio ou motivo vazio ao incluir é recusado."""
        name = (name or "").strip()
        if not name:
            raise EsteiraError("Diga o nome do check.")
        checks = self.advisory()
        if remove:
            checks.pop(name, None)
        else:
            if not (why or "").strip():
                raise EsteiraError("Diga por que o check vira só aviso (fica registrado no painel).")
            checks[name] = why.strip()[:300]
        fd = os.open(self.apath, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump({"checks": checks}, f, ensure_ascii=False)
        return checks

    # --- delegação do maestro (2026-11-27): "liberar o merge" para tasks escolhidas, até o fim do dia ---------
    def _save_delegation(self) -> None:
        fd = os.open(self.dpath, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump(self.delegation, f, ensure_ascii=False)

    @_locked
    def delegate(self, sids: list[str], until: float | None, now: float | None = None, everything: bool = False) -> dict:
        """`everything`: todas as sessões, inclusive as abertas depois. `until` None: sem prazo, até o maestro revogar.
        Pedido do maestro (2026-11-28): "não quero ter que aprovar todo merge"."""
        now = now or time.time()
        if not sids and not everything:
            raise EsteiraError("Marque ao menos uma task para delegar.")
        if until is not None and until <= now:
            raise EsteiraError("A delegação precisa terminar no futuro.")
        self.delegation = {"sids": [] if everything else sorted(set(sids)), "all": bool(everything), "until": until,
                           "granted_at": now, "ended": None}
        self._save_delegation()
        if self.batch and self.batch["status"] == "proposed" and self.batch.get("by") == "mestra" \
                and self.delegated([i["sid"] for i in self.batch["items"]], now):
            self.batch.update(status="running", approved_at=now, approved_by="delegação do maestro")
            self._save()
        return self.delegation

    @_locked
    def revoke(self, reason: str) -> None:
        if self.delegation and not self.delegation.get("ended"):
            self.delegation["ended"] = {"reason": reason, "ts": time.time()}
            self._save_delegation()

    def _alive(self, now: float | None = None) -> bool:
        d = self.delegation
        return bool(d and not d.get("ended") and (d.get("until") is None or (now or time.time()) < d["until"]))

    def delegated(self, sids: list[str], now: float | None = None) -> bool:
        d = self.delegation
        return bool(self._alive(now) and sids and (d.get("all") or set(sids) <= set(d["sids"])))

    def view_delegation(self, now: float | None = None) -> dict | None:
        d = self.delegation
        if not d:
            return None
        return {**d, "active": self._alive(now)}

    # --- propor ---------------------------------------------------------------------------------
    @_locked
    def propose(self, prs: list[dict], by: str, now: float | None = None) -> dict:
        """`prs`: [{"pr": 2137, "sid": "…"}] na ordem desejada. Gêmea da develop (mesmo commit de um PR do
        master do lote) vira par do master; o resto entra na ordem dada."""
        if self.batch and self.batch["status"] == "halted":
            self._clear_harmless_halt()
        if self.batch and self.batch["status"] in ("proposed", "running", "halted"):
            if self.batch["status"] == "halted":
                raise EsteiraError(f"A esteira parou ({(self.batch.get('halt') or {}).get('reason')}). Só o maestro "
                                   "libera: leve a ele o diagnóstico e a sua recomendação.")
            raise EsteiraError("Já há um lote " + ("esperando a sua aprovação" if self.batch["status"] == "proposed"
                                                   else "rodando") + ". Cancele antes de propor outro.")
        if not prs:
            raise EsteiraError("O lote está vazio.")
        views = []
        for p in prs:
            v = self.gh.view(int(p["pr"]))
            if v.get("state") != "OPEN":
                raise EsteiraError(f"O PR #{v['number']} não está aberto ({v.get('state')}).")
            bad = failing_checks(v, self.advisory())
            if bad:
                raise EsteiraError(f"O PR #{v['number']} tem check falhando: {', '.join(bad)}.")
            if v.get("mergeable") == "CONFLICTING":
                raise EsteiraError(f"O PR #{v['number']} tem conflito com a base.")
            views.append((v, p.get("sid")))
        mains, twins = [], []
        for v, sid in views:
            (twins if v["baseRefName"] == "develop" else mains).append((v, sid))
        items = []
        for v, sid in mains:
            items.append({"pr": v["number"], "title": v.get("title", ""), "base": v["baseRefName"], "url": v.get("url"),
                          "sha": v["headRefOid"], "sid": sid, "state": "pending", "note": "", "twin": None})
        # A gêmea da develop é achada pelo commit mesmo sem vir na lista (a Mestra leu assim o papel, e é o
        # natural: o maestro pensa no PR, não no par). Só entra se estiver aberta e limpa.
        listed = {v["number"] for v, _ in views}
        if mains:
            for v in self.gh.open_on("develop"):
                if v["number"] not in listed and any(v["headRefOid"] == m["headRefOid"] for m, _ in mains) \
                        and not failing_checks(v, self.advisory()) and v.get("mergeable") != "CONFLICTING":
                    twins.append((v, None))
        for v, sid in twins:
            host = next((i for i in items if i["sha"] == v["headRefOid"] and not i["twin"]), None)
            twin = {"pr": v["number"], "title": v.get("title", ""), "base": v["baseRefName"], "sha": v["headRefOid"],
                    "url": v.get("url"), "state": "pending"}
            if host:
                host["twin"] = twin
            else:  # develop sozinho (sem par no master): entra como item próprio
                items.append({**twin, "sid": sid, "note": "", "twin": None})
        if any(not i.get("sid") for i in items):
            raise EsteiraError("Todo PR do lote precisa da sessão dona (ela acompanha a pipeline e finaliza).")
        self.batch = {"id": f"lote-{int(now or time.time())}", "status": "proposed", "by": by,
                      "proposed_at": now or time.time(), "approved_at": None, "approved_by": None, "halt": None,
                      "items": items}
        if by == "mestra" and self.delegated([i["sid"] for i in items], now):
            # O maestro delegou estas tasks: o servidor aprova na hora (a Mestra não ganha a ação de aprovar).
            self.batch.update(status="running", approved_at=now or time.time(), approved_by="delegação do maestro")
        self._save()
        return self.batch

    def _clear_harmless_halt(self) -> None:
        """Parada sem risco: todos os PRs do lote já entraram (o GitHub confirma) e nenhuma pipeline falhou. Aí não
        há o que decidir, e o lote fecha como concluído. Com falha de pipeline, conflito, check vermelho ou commit
        mudado sem merge, a esteira segue parada até o maestro liberar."""
        b = self.batch
        if any("pipeline" in (i.get("note") or "") and "falhou" in (i.get("note") or "") for i in b["items"]):
            return
        prs = [i for i in b["items"]] + [i["twin"] for i in b["items"] if i.get("twin")]
        try:
            if all(self.gh.view(p["pr"]).get("state") == "MERGED" for p in prs):
                b.update(status="done", halt={**(b.get("halt") or {}), "cleared": "todos os PRs já tinham entrado"})
                self._save()
        except EsteiraError:
            return

    # --- aprovar / cancelar (só o maestro; o servidor confere o ator) ----------------------------
    @_locked
    def approve(self, now: float | None = None) -> dict:
        if not self.batch or self.batch["status"] != "proposed":
            raise EsteiraError("Não há lote esperando aprovação.")
        self.batch.update(status="running", approved_at=now or time.time(), approved_by="maestro")
        self._save()
        return self.batch

    @_locked
    def cancel(self, reason: str = "cancelado pelo maestro") -> dict:
        if not self.batch or self.batch["status"] not in ("proposed", "running", "halted"):
            raise EsteiraError("Não há lote para cancelar.")
        prev = self.batch.get("halt")
        self.batch.update(status="cancelled", halt={"reason": reason, "ts": time.time(), "after": prev})
        self._save()
        return self.batch

    def _halt(self, item: dict | None, reason: str) -> None:
        if item:
            item["state"], item["note"] = "failed", reason
        self.batch.update(status="halted", halt={"reason": reason, "pr": item and item["pr"], "ts": time.time()})
        self._save()
        # A parada NÃO revoga mais a delegação (2026-11-28): segura a esteira até o maestro liberar, mas a
        # delegação volta a valer sozinha quando ele libera (ou quando a parada se mostra sem risco).

    # --- o motor ----------------------------------------------------------------------------------
    @_locked
    def tick(self, cards: dict[str, dict], send, end, now: float | None = None) -> str | None:
        """Uma volta do motor. `send(sid, text)` digita na sessão; `end(sid)` encerra. Devolve um evento curto
        para o registro e para acordar a Mestra (ou None se nada mudou)."""
        b = self.batch
        if not b or b["status"] != "running":
            return None
        now = now or time.time()
        item = next((i for i in b["items"] if i["state"] != "done"), None)
        if item is None:
            b["status"] = "done"
            self._save()
            return "lote concluído"
        try:
            if item["state"] == "pending":
                return self._merge_step(item, now, send)
            if item["state"] == "waiting_report":
                return self._report_step(item, cards, end)
        except EsteiraError as e:
            self._halt(item, str(e))
            return f"esteira parou no #{item['pr']}: {e}"
        return None

    def _ready(self, pr: dict) -> str | None:
        """None = pode mergear agora; "wait" = perguntar de novo; erro sobe como EsteiraError."""
        v = self.gh.view(pr["pr"])
        if v.get("state") == "MERGED":
            return "merged"
        if v.get("state") != "OPEN":
            raise EsteiraError(f"o PR #{pr['pr']} não está mais aberto ({v.get('state')})")
        if v["headRefOid"] != pr["sha"]:
            raise EsteiraError(f"o commit do #{pr['pr']} mudou depois da aprovação ({pr['sha'][:7]} → "
                               f"{v['headRefOid'][:7]}): ele volta para o maestro aprovar de novo")
        bad = failing_checks(v, self.advisory())
        if bad:
            raise EsteiraError(f"o #{pr['pr']} tem check falhando: {', '.join(bad)}")
        if v.get("mergeable") == "CONFLICTING":
            raise EsteiraError(f"o #{pr['pr']} tem conflito com a {pr['base']}")
        if v.get("mergeable") != "MERGEABLE" or pending_checks(v):
            pr["unknown"] = pr.get("unknown", 0) + 1
            if pr["unknown"] > UNKNOWN_RETRIES and not pending_checks(v):
                raise EsteiraError(f"o GitHub não diz se o #{pr['pr']} pode ser mergeado ({v.get('mergeable')})")
            return "wait"
        return None

    def _merge_step(self, item: dict, now: float, send) -> str | None:
        for pr in [item] + ([item["twin"]] if item.get("twin") else []):
            if pr["state"] == "merged":
                continue
            r = self._ready(pr)
            if r == "wait":
                self._save()
                return None
            if r != "merged":
                self.gh.merge(pr["pr"], pr["sha"])
            pr["state"], pr["merged_at"] = "merged", now
            self._save()
        if item["base"] not in PROD_BASES:
            item["state"], item["note"] = "done", f"mergeado na {item['base']} (sem pipeline de produção)"
            last = all(i["state"] == "done" for i in self.batch["items"])
            if last:
                self.batch["status"] = "done"
            self._save()
            return f"#{item['pr']} mergeado na {item['base']}" + ("; lote concluído" if last else "")
        item["state"], item["sent_at"] = "waiting_report", now
        send(item["sid"], instruction(item))
        self._save()
        return f"#{item['pr']} mergeado" + (f" (e a gêmea #{item['twin']['pr']})" if item.get("twin") else "") + \
            "; a sessão acompanha a pipeline"

    def _report_step(self, item: dict, cards: dict[str, dict], end) -> str | None:
        c = cards.get(item["sid"]) or {}
        if not c or c.get("state") == "ended":
            raise EsteiraError(f"a sessão do #{item['pr']} encerrou antes de reportar a pipeline")
        ans = c.get("last_answer") or {}
        if c.get("state") != "waiting_reply" or (ans.get("ts") or 0) < item.get("sent_at", 0):
            return None
        mk = marker(item["pr"], ans.get("text", ""))
        if not mk:
            return None  # parou sem o marcador: é uma parada comum, a Mestra cuida
        if mk[0] == "FALHOU":
            raise EsteiraError(f"a pipeline do #{item['pr']} falhou: {mk[1] or 'sem detalhe'}")
        item["state"], item["note"] = "done", "pipeline ok, finalizado"
        last = all(i["state"] == "done" for i in self.batch["items"])
        if last:  # fecha o lote na mesma volta (a Mestra viu "RODANDO" com tudo pronto por 10 s)
            self.batch["status"] = "done"
        self._save()
        end(item["sid"])
        return f"#{item['pr']} em produção e finalizado; sessão encerrada" + ("; lote concluído" if last else "")
