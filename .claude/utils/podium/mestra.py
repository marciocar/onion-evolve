"""A Mestra (RFC-0006 §15): as regras dela valem aqui, no servidor, e não na palavra dela.

Cada escrita chega com um ator: `maestro` (a página), `mestra` (o `podium ctl` rodando na sessão Mestra,
PODIUM_SLOT=mestra) ou `terminal` (o ctl rodado à mão). Para a Mestra (D15):
- toda mensagem sai assinada "[Mestra] ", e linha com "!" (roda no shell, fora das guardas) é recusada;
- comando com "/" só de uma lista fechada (não dá para assinar um comando);
- nunca aprova permissão, nunca encerra, interrompe ou mata o tmux;
- fica 15 min longe de sessão em que o maestro mexeu ("sua vez");
- insistência: a sessão repetiu o mesmo pedido 2 vezes depois das respostas dela, ou ela mandou 8
  mensagens em 1 hora para a mesma sessão → a sessão sai da mão dela até o maestro responder;
- pausa: tudo recusado.
Toda ação (feita ou recusada) vai para `actions.jsonl`, que alimenta o "Resolvi sozinha" da tela inicial.
"""
from __future__ import annotations

import json
import os
import re
import time
from difflib import SequenceMatcher
from pathlib import Path

ACTORS = ("maestro", "mestra", "terminal")
SIGN = "[Mestra] "
HANDS_OFF_S = 15 * 60
RATE_WINDOW_S = 3600
RATE_MAX = 8
REPEATS_MAX = 2
SIMILAR = 0.9
# O que ela pode fazer. Fora daqui (permissão, encerrar, interromper, matar o tmux, trazer do terminal) é do maestro.
ALLOWED = {"reply", "answer", "park", "create", "reopen", "restart", "escalate", "report"}
# Comandos com "/" que ela pode mandar (não levam assinatura): rotina do ciclo de engenharia e o diário.
SLASH_OK = re.compile(r"^/(compact|engineer:[a-z-]+|meta:diary|product:(validate-task|task-check))(\s|$)")
LOG_NAME = "actions.jsonl"
STATE_NAME = "mestra.json"


class Refused(Exception):
    """A regra recusou a ação da Mestra; a mensagem vai para ela (e para o registro)."""


def _norm(s: str) -> str:
    return re.sub(r"\s+", " ", (s or "").strip().lower())[:2000]


def _same_ask(a: str, b: str) -> bool:
    """O mesmo pedido de novo: texto quase igual E os mesmos números. "Fase 3 pronta, sigo para a 4?" e "Fase 4
    pronta, sigo para a 5?" são 90% iguais no texto, mas é progresso (o teste pegou o falso laço)."""
    return SequenceMatcher(None, a, b).ratio() >= SIMILAR and re.findall(r"\d+", a) == re.findall(r"\d+", b)


class Mestra:
    def __init__(self, state_dir: Path):
        self.state_dir = Path(state_dir)
        self.path = self.state_dir / STATE_NAME
        self.log_path = self.state_dir / LOG_NAME
        self.data = self._load()

    # --- estado persistido ---------------------------------------------------------------------
    def _load(self) -> dict:
        try:
            d = json.loads(self.path.read_text())
            return d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            return {}

    def _save(self) -> None:
        tmp = self.path.with_suffix(".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump(self.data, f, ensure_ascii=False)
        os.replace(tmp, self.path)

    def _sess(self, sid: str) -> dict:
        return self.data.setdefault("sessions", {}).setdefault(sid, {})

    @property
    def paused(self) -> bool:
        return bool(self.data.get("paused"))

    def set_paused(self, on: bool, now: float | None = None) -> None:
        self.data["paused"] = bool(on)
        self.data["paused_at"] = (now or time.time()) if on else None
        self._save()
        self.log("maestro", "pause" if on else "resume", None, ok=True, now=now)

    def blocked(self, sid: str) -> dict | None:
        return self._sess(sid).get("blocked") if sid in self.data.get("sessions", {}) else None

    def view_sessions(self, now: float | None = None) -> dict:
        """Por sessão, o que importa à Mestra e à tela: fora da Mestra, maestro mexendo, última mensagem dela."""
        now = now or time.time()
        out = {}
        for sid, s in (self.data.get("sessions") or {}).items():
            left = HANDS_OFF_S - (now - s["touched"]) if s.get("touched") else 0
            v = {"blocked": s.get("blocked"), "last": s.get("last"), "ask": s.get("ask"), "report": s.get("report"),
                 "hands_off_min": int(left // 60) + 1 if left > 0 else 0}
            if v["blocked"] or v["last"] or v["hands_off_min"] or v["ask"] or v["report"]:
                out[sid] = v
        return out

    def status(self, sid: str) -> dict:
        s = self.data.get("sessions", {}).get(sid) or {}
        return {"blocked": s.get("blocked"), "last": s.get("last"), "touched": s.get("touched")}

    # --- o maestro mexeu ----------------------------------------------------------------------
    def touch(self, sid: str, now: float | None = None) -> None:
        """O maestro agiu nesta sessão: começa a janela "sua vez" e devolve a sessão à Mestra, se estava fora."""
        s = self._sess(sid)
        s["touched"] = now or time.time()
        if s.get("blocked"):
            s["blocked"] = None
            s["asks"] = []
        self._save()

    def hand_over(self, sid: str, mode: str = "", note: str = "", now: float | None = None) -> None:
        """O maestro pediu à Mestra para cuidar desta sessão: tira a janela "sua vez", devolve a sessão a ela e
        marca o pedido em andamento (o cartão mostra "Mestra analisando…" até ela entregar)."""
        s = self._sess(sid)
        s.update(touched=None, blocked=None, asks=[], repeats=0,
                 ask={"mode": mode, "note": note[:300], "ts": now or time.time()} if mode else None)
        self._save()

    def report(self, sid: str, mode: str, text: str, now: float | None = None) -> dict:
        """Nota da Mestra no cartão da sessão: análise sem decisão a tomar, resumo, ou o que ela fez."""
        s = self._sess(sid)
        s["report"] = {"mode": mode, "text": text[:6000], "ts": now or time.time()}
        s["ask"] = None
        self._save()
        return s["report"]

    def delivered_ask(self, sid: str) -> None:
        s = self.data.get("sessions", {}).get(sid)
        if s and s.get("ask"):
            s["ask"] = None
            self._save()

    # --- a regra -------------------------------------------------------------------------------
    def check(self, action: str, sid: str | None, body: dict, ask: str, now: float | None = None) -> dict:
        """Confere uma ação da Mestra e devolve o corpo que segue (assinado). `ask` é o pedido atual da sessão
        (a última resposta ou a pergunta aberta), usado para medir progresso. Recusa com Refused."""
        now = now or time.time()
        if self.paused:
            raise Refused("A Mestra está pausada pelo maestro.")
        if action not in ALLOWED:
            raise Refused(f"'{action}' é do maestro (permissão, encerrar, interromper e matar o tmux não são da Mestra).")
        body = dict(body)
        if sid:
            s = self._sess(sid)
            if s.get("blocked"):
                raise Refused(f"Esta sessão está com o maestro ({s['blocked'].get('reason')}). Ela volta para você quando ele responder.")
            # "sua vez" segura só o que mexe na sessão; escalar ao maestro e deixar nota no cartão falam com ele
            if s.get("touched") and now - s["touched"] < HANDS_OFF_S and action not in ("escalate", "report"):
                mins = int((HANDS_OFF_S - (now - s["touched"])) // 60) + 1
                raise Refused(f"O maestro mexeu nesta sessão agora há pouco. Deixe com ele por mais {mins} min.")
        if action == "create" and str(body.get("prompt") or "").strip():
            # O primeiro pedido de uma sessão nova segue as mesmas regras da resposta (achado da passada adversarial)
            body["prompt"] = self._signed(str(body["prompt"]))
        if action in ("reply", "answer"):
            text = str(body.get("text") or "")
            if text.strip():
                body["text"] = self._signed(text)
            if isinstance(body.get("answers"), list):
                body["answers"] = [({**a, "text": SIGN + str(a["text"]).strip()} if isinstance(a, dict) and
                                    str(a.get("text") or "").strip() and not str(a["text"]).strip().startswith(SIGN.strip())
                                    else a) for a in body["answers"]]
            if sid:
                self._insistence(sid, ask, now)
        return body

    @staticmethod
    def _signed(text: str) -> str:
        """Linha com "!" é recusada (roda no shell, fora das guardas); comando com "/" só da lista; o resto sai
        assinado. LIMITE declarado: o texto depois de um comando da lista passa sem assinatura (o /compact com
        instrução é uso legítimo); decisão do maestro de 2026-11-30, levada ao core como pergunta aberta."""
        stripped = text.lstrip()
        if stripped.startswith("!"):
            raise Refused("Linha com '!' roda no shell, fora das guardas da sessão: não é da Mestra.")
        if stripped.startswith("/"):
            if not SLASH_OK.match(stripped):
                raise Refused("Esse comando com '/' não está na lista da Mestra (compact, engineer:*, meta:diary, "
                              "product:validate-task, product:task-check).")
            return text
        return text if stripped.startswith(SIGN.strip()) else SIGN + stripped

    def _insistence(self, sid: str, ask: str, now: float) -> None:
        s = self._sess(sid)
        recent = [t for t in s.get("sent", []) if now - t < RATE_WINDOW_S]
        if len(recent) >= RATE_MAX:
            self._block(sid, f"{RATE_MAX} mensagens da Mestra em 1 hora", now)
        asks = s.get("asks", [])
        a = _norm(ask)
        if a and asks and _same_ask(asks[-1], a):
            repeats = s.get("repeats", 0) + 1
        else:
            repeats = 0
        if repeats >= REPEATS_MAX:
            self._block(sid, "a sessão repetiu o mesmo pedido depois das respostas da Mestra (sem progresso)", now)
        s["repeats"] = repeats
        s["asks"] = (asks + [a])[-5:]

    def _block(self, sid: str, reason: str, now: float) -> None:
        s = self._sess(sid)
        s["blocked"] = {"since": now, "reason": reason}
        self._save()
        raise Refused(f"Parei de falar com esta sessão: {reason}. Leve ao maestro com o histórico (podium ctl escalate).")

    def sent(self, sid: str | None, text: str, now: float | None = None) -> None:
        """A ação passou: conta para o teto e vira a marca "Mestra respondeu" do cartão."""
        if not sid:
            return
        now = now or time.time()
        s = self._sess(sid)
        s["sent"] = [t for t in s.get("sent", []) if now - t < RATE_WINDOW_S] + [now]
        s["last"] = {"ts": now, "text": (text or "")[:300]}
        s["ask"] = None  # agiu na sessão: o pedido do cartão foi atendido
        self._save()

    # --- registro ------------------------------------------------------------------------------
    def log(self, actor: str, action: str, sid: str | None, ok: bool, detail: str = "", title: str = "",
            now: float | None = None) -> None:
        row = {"ts": now or time.time(), "actor": actor, "action": action, "sid": sid, "title": title[:120],
               "ok": ok, "detail": (detail or "")[:500]}
        fd = os.open(self.log_path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        with os.fdopen(fd, "a") as f:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")

    def history(self, limit: int = 50, actor: str | None = "mestra") -> list[dict]:
        try:
            lines = self.log_path.read_text().splitlines()[-2000:]
        except OSError:
            return []
        rows = []
        for ln in reversed(lines):
            try:
                r = json.loads(ln)
            except ValueError:
                continue
            if actor and r.get("actor") != actor:
                continue
            rows.append(r)
            if len(rows) >= limit:
                break
        return rows

    # --- escaladas (pendências estruturadas para a tela inicial, D12) ----------------------------
    def escalate(self, sid: str, summary: str, options: list[str], recommend: int | None, why: str,
                 now: float | None = None) -> dict:
        # Sem corte curto: a opção clicada é o texto que vai à sessão. Medido em 2026-11-29: o limite de 200 caracteres
        # cortou "Aprovar com ajustes: (a)…(b) atualizar o livro de" e o item (c) nunca chegou à sessão.
        esc = {"sid": sid, "ts": now or time.time(), "summary": summary[:3000], "options": [o[:3000] for o in options][:8],
               "recommend": recommend if recommend is not None and 0 <= recommend < len(options) else None,
               "why": why[:2000]}
        self.data.setdefault("escalations", {})[sid] = esc
        if sid in self.data.get("sessions", {}):
            self.data["sessions"][sid]["ask"] = None  # a escalada entrega o pedido do cartão
        self._save()
        return esc

    def resolve(self, sid: str) -> None:
        if self.data.get("escalations", {}).pop(sid, None) is not None:
            self._save()

    # --- propostas de trabalho novo (D17, F12.6): a Mestra sugere tasks; abrir a sessão é do maestro ----------
    def propose_task(self, task_id: str, title: str, url: str, why: str, now: float | None = None) -> dict:
        task_id, title = (task_id or "").strip(), (title or "").strip()
        if not task_id or not title:
            raise Refused("Proposta precisa do id e do título da task.")
        props = self.data.setdefault("proposals", [])
        if any(p["task_id"] == task_id and p["status"] == "open" for p in props):
            raise Refused("Essa task já está proposta.")
        p = {"id": f"P{len(props) + 1}", "task_id": task_id[:40], "title": title[:200], "url": (url or "")[:300],
             "why": (why or "")[:1000], "ts": now or time.time(), "status": "open"}
        props.append(p)
        self._save()
        return p

    def close_proposal(self, pid: str, status: str) -> dict:
        for p in self.data.get("proposals", []):
            if p["id"] == pid and p["status"] == "open":
                p["status"] = status
                self._save()
                return p
        raise Refused("Proposta não encontrada.")

    def proposals(self) -> list[dict]:
        return [p for p in self.data.get("proposals", []) if p["status"] == "open"]

    def escalations(self) -> list[dict]:
        return sorted(self.data.get("escalations", {}).values(), key=lambda e: e["ts"])
