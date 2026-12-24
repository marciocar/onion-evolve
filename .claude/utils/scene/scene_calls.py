#!/usr/bin/env python3
"""scene_calls.py: o bloco `calls` da cena, o que espera o maestro, com fonte e idade (KG-vps-543, fatia 1).

Uso:
  python3 -I scene_calls.py <cena.yaml> [--calls <censo.tsv>] [--tsv <pulse-latest.tsv>] [--operator]

Projeta fontes que já existem, sem fila própria e sem chamar o `gh`:
  ask      `maestro-ask.sh list --tsv`, lido na hora (o registro das perguntas ao maestro desta máquina);
  merge    o arquivo que `decide-census.sh --tsv --measure` gravou (padrão: ${ONION_CALLS_DIR:-$XDG_STATE_HOME/onion/calls}/
           decide-latest.tsv). Só entra a linha cujo `actor` é maestro-com-!: o PR que a sessão mergeia não é do maestro;
  session  ainda sem sinal estruturado (fatia 2): sai «unmeasured» com o motivo, nunca vazia.

Saída: {"sources": [...], "items": [...]}, na forma de schema/scene-calls.v1.schema.json. As regras:
  - fonte ausente ou inválida vira `unmeasured`, sem item. Zero item só quer dizer «nada» com TODAS as fontes `measured`;
  - o que a medição não podia trazer não sai `measured`: censo sem repo pedido e linha de actor desconhecido são `degraded`;
  - fonte velha (`stale`) mantém os itens: é o último conhecido, e a hora está em `at`;
  - pergunta vencida sai `unconfirmed`; sessão ociosa com fila pronta não entra (é da batuta);
  - `id` é opaco: HMAC com sal do processo. Um hash simples de «repo#número» se adivinha por tentativa. O id muda quando
    o servidor reinicia;
  - a visão pública é o PADRÃO: sem `label`, sem estação gerada pelo discover (o id dela é o nome do repo) e com a outra
    máquina como `machine-1`. A do operador (`--operator`) leva os três. O `since` do PR sai arredondado à hora na pública:
    ao segundo, num repo público, ele permitiria achar o PR. O `--operator` só rege este bloco, não o resto do /api/state.

Só leitura. Códigos de saída: 0 projetado (o JSON diz o que não foi medido) · 2 uso, ou cena ilegível ou inválida.
"""
import datetime as _dt
import hashlib
import hmac
import json
import os
import re
import secrets
import stat
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import adapter_baton_pulse as pulse  # noqa: E402
import scene_lint  # noqa: E402

ASK_TOOL = os.path.join(HERE, "..", "orchestration", "maestro-ask.sh")
ASK_HEADER = ["key", "owner", "session", "since", "deadline", "state", "question"]
ASK_STATES = {"viva": "open", "vencida": "unconfirmed"}
# O cabeçalho do decide-census.sh --tsv --measure; a bancada compara os dois. Mudou lá, muda aqui no mesmo PR.
CENSUS_HEADER = ["kind", "ref", "origin", "label", "state", "via", "options", "incoming", "actor", "action", "hint", "ask", "since"]
MAESTRO_ACTOR = "maestro-com-!"
MERGE_ACTORS = (MAESTRO_ACTOR, "faço-eu", "outro-dono")   # os da linha merge no decide-census.sh
ASK_TTL_S = 2.5   # por quanto tempo o servidor reaproveita a leitura das perguntas
CENSUS_MAX = 4 * 1024 * 1024
ISO_RE = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z")
NO_SIGNAL = "a sessão ainda não publica o sinal de que espera resposta"
DEMO = "cena de demonstração: nenhuma fonte real é lida"
SALT = secrets.token_bytes(16)


def default_census():
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(os.environ.get("ONION_CALLS_DIR") or os.path.join(state, "onion", "calls"), "decide-latest.tsv")


def ask_dir():
    """O mesmo caminho que o maestro-ask.sh calcula: aqui só para saber se o registro existe."""
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("ONION_ASK_DIR") or os.path.join(state, "onion", "maestro-asks")


def _source(kind, status, reason="", at=None, age_s=None, machine=None):
    return {"kind": kind, "machine": machine, "status": status, "at": at, "age_s": age_s,
            "stale_after": pulse.DEFAULT_STALE_AFTER, "reason": reason}


def _rows(text, header):
    """Linhas do TSV como dicionários; None se o cabeçalho não é o do contrato ou falta célula. Só o \\n separa linhas."""
    lines = text.split("\n")
    if lines[0].split("\t") != header:
        return None
    cells = [ln.split("\t", len(header) - 1) for ln in lines[1:] if ln]
    return None if any(len(c) != len(header) for c in cells) else [dict(zip(header, c)) for c in cells]


def read_asks(now):
    """(fonte, itens crus) do registro de perguntas."""
    if not os.path.isdir(ask_dir()):
        return _source("ask", "unmeasured", "o registro de perguntas não existe"), []
    # sem ler ou atravessar a pasta, o glob do maestro-ask.sh volta vazio com rc 0: seria «nada» sem ter medido
    if not os.access(ask_dir(), os.R_OK | os.X_OK):
        return _source("ask", "unmeasured", "o registro de perguntas não pode ser aberto"), []
    try:
        run = subprocess.run(["bash", ASK_TOOL, "list", "--tsv"], capture_output=True, timeout=10)
        rows = _rows(run.stdout.decode("utf-8"), ASK_HEADER) if run.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired, UnicodeDecodeError):
        rows = None
    if rows is None:
        return _source("ask", "unmeasured", "o registro de perguntas não pôde ser lido"), []
    items, bad = [], 0
    for r in rows:
        state = ASK_STATES.get(r.get("state"))
        if state is None or not ISO_RE.fullmatch(r["since"]) or not ISO_RE.fullmatch(r["deadline"]):
            bad += 1
            continue
        items.append({"kind": "ask", "ref": r["key"], "repo": r["key"].partition("#")[0], "since": r["since"], "state": state,
                      "label": f"{r['key']}: {r['question']}" if r.get("question") else r["key"]})
    status, reason = ("degraded", f"{bad} pergunta(s) fora da forma") if bad else ("measured", "")
    return _source("ask", status, reason, pulse._iso(now), 0), items


class AskCache:
    """Reaproveita a leitura das perguntas por ASK_TTL_S, contados do INÍCIO dela; vencida, lê de novo antes de responder.

    Uma leitura por vez: quem esperou aceita a que começou depois do seu pedido, mesmo que ela tenha demorado mais que o
    prazo. A idade e a hora são as da leitura, não as do pedido. Falha que levanta exceção não fica guardada.
    """

    def __init__(self, ttl=ASK_TTL_S, clock=time.monotonic):
        self.ttl, self.clock, self.lock, self.started, self.value = ttl, clock, threading.Lock(), None, None

    def __call__(self, now):
        asked = self.clock()
        with self.lock:
            if self.started is None or (self.clock() - self.started >= self.ttl and self.started < asked):
                started = self.clock()
                self.value, self.started = read_asks(_dt.datetime.now(_dt.timezone.utc).timestamp()), started
            source, items = self.value
            age = None if source["age_s"] is None else max(0, int(self.clock() - self.started))
            return dict(source, age_s=age), [dict(i) for i in items]


def read_merges(path, now):
    """(fonte, itens crus) do último censo gravado."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
        try:   # numa pasta o os.open passa e o os.fdopen levanta sem fechar: confere antes e fecha sempre
            st, raw = os.fstat(fd), None
            if stat.S_ISREG(st.st_mode):
                with os.fdopen(fd, "rb", closefd=False) as fh:
                    raw = fh.read(CENSUS_MAX + 1)
        finally:
            os.close(fd)
        rows = _rows(raw.decode("utf-8"), CENSUS_HEADER) if raw is not None and len(raw) <= CENSUS_MAX else None
    except FileNotFoundError:
        return _source("merge", "unmeasured", "o censo de PRs ainda não foi gravado"), []
    except (OSError, UnicodeDecodeError):
        rows = None
    # a linha measure fecha o censo: sem ela o arquivo foi cortado, ou é de um censo sem --measure
    if not rows or rows[-1]["kind"] != "measure" or rows[-1]["ref"] != "merge":
        return _source("merge", "unmeasured", "o censo de PRs está fora do contrato ou cortado"), []
    done, scope = rows[-1]["state"], rows[-1]["label"]
    if done not in ("MEASURED", "PARTIAL") or not re.fullmatch(r"[0-9]{1,4}/[0-9]{1,4}", scope):
        return _source("merge", "unmeasured", "o censo não conseguiu medir os PRs"), []
    status, reason = ("measured" if done == "MEASURED" else "degraded"), "repos medidos: " + scope.replace("/", " de ")
    if int(scope.partition("/")[2]) < 2:   # só este repo: os PRs dele são da sessão, a medição não podia trazer item
        status, reason = "degraded", "o censo não pediu outro repo, e só PR de outro repo espera o maestro"
    merges = [r for r in rows if r["kind"] == "merge"]
    unknown = sum(r["actor"] not in MERGE_ACTORS for r in merges)
    if unknown:
        status, reason = "degraded", f"{reason}; {unknown} PR(s) com responsável desconhecido"
    age = int(now - st.st_mtime)
    if age < -pulse.CLOCK_SKEW_S:
        status, age, reason = "degraded", None, reason + "; relógio adiantado"
    else:
        age = max(0, age)
        if age > pulse.DEFAULT_STALE_AFTER:
            status, reason = "stale", reason + "; o censo está velho"   # a idade vai em age_s: aqui ela mudaria a revisão a cada minuto
    items = []
    for r in merges:
        if r["actor"] != MAESTRO_ACTOR:
            continue
        items.append({"kind": "merge", "ref": r["ref"], "repo": r["ref"].rpartition("#")[0].rpartition("/")[2],
                      "since": r["since"] if ISO_RE.fullmatch(r["since"]) else None, "state": "open", "label": f"{r['ref']}: {r['label']}"})
    return _source("merge", status, reason, pulse._iso(st.st_mtime), age), items


def station_of(repo, scene, result, operator):
    """O posto DESTA máquina que tem o repo, ou None (nenhum, ou mais de um). O gerado pelo discover só sai ao operador."""
    if not repo:
        return None
    srcs, found = scene.get("sources") or {}, set()
    for a in scene.get("actors") or []:
        b = a.get("binding") or {}
        m = b.get("match") or {}
        if b.get("kind") == "session" and m.get("repo") == repo and (srcs.get(b.get("source")) or {}).get("machine") is None \
                and m.get("host") in (None, "", pulse.this_host()):
            found.add((a.get("station"), True))
    for a in (result or {}).get("actors") or []:
        title = f"Sessão {repo}"
        if a.get("discovered") and "--" not in a["station"] and (a["title"] == title or a["title"].startswith(title + " · ")):
            found.add((a["station"], False))
    if len(found) != 1:
        return None
    station, declared = found.pop()
    return station if declared or operator else None


def unmeasured(reason):
    return {"sources": [_source(k, "unmeasured", reason) for k in ("session", "ask", "merge")], "items": []}


def project(scene, result=None, census=None, now=None, operator=False, demo=False, salt=SALT, asks_reader=None):
    now = now if now is not None else _dt.datetime.now(_dt.timezone.utc).timestamp()
    if demo:
        return unmeasured(DEMO)
    asks, ask_items = (asks_reader or read_asks)(now)
    merges, merge_items = read_merges(census or default_census(), now)
    sources = [_source("session", "unmeasured", NO_SIGNAL), asks, merges]
    # de outra máquina nada disto chega ainda: cada classe dela é dita não medida, e a tela não pode afirmar o vazio
    remote = sorted({s["machine"] for s in (scene.get("sources") or {}).values() if s.get("machine") is not None})
    for i, name in enumerate(remote, 1):
        sources += [_source(k, "unmeasured", NO_SIGNAL if k == "session" else "esta fonte não chega da outra máquina",
                            machine=name if operator else f"machine-{i}") for k in ("session", "ask", "merge")]
    items = []
    for it in ask_items + merge_items:
        out = {"id": hmac.new(salt, f"{it['kind']}|{it['ref']}".encode("utf-8"), hashlib.sha256).hexdigest()[:16],
               "kind": it["kind"], "station": station_of(it["repo"], scene, result, operator),
               "since": it["since"], "state": it["state"]}
        if operator:
            out["label"] = it["label"]
        elif it["kind"] == "merge" and it["since"]:
            out["since"] = it["since"][:14] + "00:00Z"
        items.append(out)
    return {"sources": sources, "items": items}


def signature(calls):
    """O que muda a revisão do /api/state: tudo, menos a idade e a hora da pergunta (lida a cada pedido, mudaria sempre)."""
    src = [{k: v for k, v in s.items() if k != "age_s" and not (k == "at" and s["kind"] == "ask")} for s in calls["sources"]]
    return json.dumps([src, calls["items"]], ensure_ascii=False, sort_keys=True)


def main(argv):
    paths, census, tsv, operator = [], None, None, False
    it = iter(argv)
    try:
        for a in it:
            if a == "--calls":
                census = next(it)
            elif a == "--tsv":
                tsv = next(it)
            elif a == "--operator":
                operator = True
            elif a.startswith("--"):
                raise ValueError(a)
            else:
                paths.append(a)
        if len(paths) != 1:
            raise ValueError("scene")
    except (StopIteration, ValueError):
        print(__doc__, file=sys.stderr)
        return 2
    try:
        scene = scene_lint.load_yaml(paths[0])
        with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
            defects = scene_lint.lint(scene, json.load(fh))
    except Exception as exc:  # noqa: BLE001
        print(f"scene-calls: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if defects:
        print(f"scene-calls: NOT MEASURED: the scene has {len(defects)} defect(s); run scene_lint.py", file=sys.stderr)
        return 2
    result, _ = pulse.resolve(scene, tsv or pulse.default_tsv())
    print(json.dumps(project(scene, result, census, operator=operator), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
