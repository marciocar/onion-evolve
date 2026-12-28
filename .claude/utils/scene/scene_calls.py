#!/usr/bin/env python3
"""scene_calls.py: o bloco `calls` da cena, o que espera o maestro, com fonte e idade (KG-vps-543, fatia 1).

Uso:
  python3 -I scene_calls.py <cena.yaml> [--calls <censo.tsv>] [--tsv <pulse-latest.tsv>] [--operator]

Projeta fontes que já existem, sem fila própria e sem chamar o `gh`:
  ask      `maestro-ask.sh list --tsv`, lido na hora (o registro das perguntas ao maestro desta máquina);
  merge    o arquivo que `decide-census.sh --tsv --measure` gravou (padrão: ${ONION_CALLS_DIR:-$XDG_STATE_HOME/onion/calls}/
           decide-latest.tsv). Só entra a linha cujo `actor` é maestro-com-!: o PR que a sessão mergeia não é do maestro.
           Com maestro-merge-repos.txt na mesma pasta, só os repos dele viram pedido (SAC-1670);
  session  `claude agents --json` (a forma suportada de ler o estado das sessões vivas) cruzado com o registro que o hook
           session-waiting.sh grava por sessão. A lista basta para «measured»; o registro só acrescenta desde quando e o
           motivo, e a falta dele vira contagem no motivo da fonte. A sessão que terminou o turno e está no prompt é contada no motivo e não vira item.

Saída: {"sources": [...], "items": [...]}, na forma de schema/scene-calls.v1.schema.json. As regras:
  - fonte ausente ou inválida vira `unmeasured`, sem item. Zero item só quer dizer «nada» com TODAS as fontes `measured`;
  - o que a medição não podia trazer não sai `measured`: censo sem repo pedido e linha de actor desconhecido são `degraded`;
  - fonte velha (`stale`) mantém os itens: é o último conhecido, e a hora está em `at`;
  - pergunta vencida sai `unconfirmed`; sessão ociosa com fila pronta não entra (é da batuta);
  - `id` é opaco: HMAC com sal. Um hash simples de «repo#número» se adivinha por tentativa. No servidor o sal é o do arquivo
    call-id-salt (0600, na pasta do censo), e o mesmo pedido mantém o id depois de reiniciar (KG-vps-612). Sem poder usar o
    arquivo, o servidor diz isso no stderr e usa um sal do processo, como este comando sempre faz: aí o id não dura. O id da
    pergunta sai do texto dela, das opções (rótulo, efeito, recomendada e card) e de quantas vezes a chave já fechou: muda se o texto ou as opções mudam, e se ela é solta e
    refeita; renovar só o prazo não o muda. O da visão pública é outro, e não fecha nada (session_signal.py answer);
  - a sessão desta máquina leva `wait` na visão do operador: o que ela espera, o efeito do sim e do não e onde responder. O
    comando e a pergunta não chegam a fonte nenhuma daqui, e a frase diz isso (KG-vps-861);
  - a visão pública é o PADRÃO: sem `label`, sem `wait`, sem estação gerada pelo discover (o id dela é o nome do repo) e com a outra
    máquina como `machine-1`. A do operador (`--operator`) leva os três. O `since` do PR sai arredondado à hora na pública:
    ao segundo, num repo público, ele permitiria achar o PR. O `--operator` só rege este bloco, não o resto do /api/state.

Só leitura. Códigos de saída: 0 projetado (o JSON diz o que não foi medido) · 2 uso, ou cena ilegível ou inválida.
"""
import collections
import contextlib
import copy
import datetime as _dt
import hashlib
import hmac
import json
import os
import re
import secrets
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import adapter_baton_pulse as pulse  # noqa: E402
import scene_lint  # noqa: E402

ASK_TOOL = os.path.join(HERE, "..", "orchestration", "maestro-ask.sh")
LIVENESS = os.path.join(HERE, "..", "orchestration", "session-liveness.sh")   # a regra única de «sessão viva»
ASK_LIST = ("list", "--tsv", "--options")
ASK_HEADER = ["key", "owner", "session", "since", "deadline", "state", "options", "question"]
ASK_STATES = {"viva": "open", "vencida": "unconfirmed"}
# O cabeçalho do decide-census.sh --tsv --measure; a bancada compara os dois. Mudou lá, muda aqui no mesmo PR.
CENSUS_HEADER = ["kind", "ref", "origin", "label", "state", "via", "options", "incoming", "actor", "action", "hint", "ask", "since"]
MAESTRO_ACTOR = "maestro-com-!"
MERGE_ACTORS = (MAESTRO_ACTOR, "faço-eu", "outro-dono")   # os da linha merge no decide-census.sh
ASK_TTL_S = 2.5   # por quanto tempo o servidor reaproveita a leitura das perguntas
CENSUS_MAX = 4 * 1024 * 1024
ISO_RE = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z", re.ASCII)
WAIT_REASONS = {"permission": "permissão", "question": "pergunta", "idle_input": "parada no prompt"}
# Os valores que a doc do `claude agents --json` lista; outro valor degrada a fonte. Medido em 2026-12-24, 04:58 UTC, numa
# sessão descartável com uma AskUserQuestion aberta: `busy` aos 4 s, e {"status": "waiting", "waitingFor": "input needed"}
# aos 8 s; fora da espera a chave waitingFor não vem. Os outros valores dela vêm da doc (WAIT_KINDS); o texto cru só vai ao
# `label`, que a visão pública não leva.
# waitingFor -> tipo da espera (KG-vps-861). Fonte: a tabela de campos de code.claude.com/docs/en/agent-view, lida em 2026-12-28.
# «worker request» também está lá, sem explicação: fica de fora e sai como `unknown`, igual a qualquer valor novo.
WAIT_KINDS = {"permission prompt": "permission", "sandbox request": "permission", "input needed": "question", "dialog open": "dialog"}
WAIT_WHAT = {
    "permission": "Quer a sua licença para uma ação, como rodar um comando. Qual é a ação, só a própria sessão mostra.",
    "question": "Fez uma pergunta e espera a sua resposta. O texto dela só a própria sessão mostra.",
    "dialog": "Está com um menu aberto. Pode ser um que você mesmo abriu.",
    "unknown": "Espera você, mas não se sabe por quê.",
}
WAIT_SANDBOX = "Quer a sua licença para algo que a área isolada (sandbox) dela não deixa. O que é, só a própria sessão mostra."
WAIT_MAYBE_OVER = "Há um registro de pedido, mas a lista de sessões não confirma que ela espera: ele pode já ter sido atendido."
WAIT_OLD_CAUSE = "Ela espera você, mas o motivo vem de um registro que pode ser de um pedido anterior."
WAIT_OPTIONS = [{"label": "Sim", "effect": "A sessão faz a ação que pediu e segue o trabalho. O terminal pode oferecer também um «sim» que "
                                    "libera mais do que esta ação, às vezes para sempre. Se quer liberar só desta vez, escolha o «sim» simples."},
                {"label": "Não", "effect": "A ação não é feita, e você pode dizer à sessão o que fazer no lugar."}]
LIVE_STATUS = ("busy", "waiting", "idle", "shell")   # shell: parada no prompt, com comando dela em segundo plano (visto em 2026-12-27)
BG_ENDED = ("done", "failed", "stopped")
BG_STATES = ("working", "blocked", *BG_ENDED)
SESSIONS_TTL = 10.0       # segundos: cada leitura sobe um processo do claude, e a página pergunta sem parar
SESSIONS_RETRY = 2.0       # depois de UMA leitura que falhou; a segunda falha seguida volta ao passo normal
SESSIONS_KEEP = 20.0      # leitura mais velha que isto não responde mais: o pedido espera a nova
SESSIONS_WAIT = 1.0       # e espera no máximo isto, contado do início da leitura
SESSIONS_TIMEOUT = 3.0    # teto do `claude agents`: medido entre 0,16 e 0,22 s com a máquina em carga 14 (2026-12-24)
BAD_JSON = (OSError, ValueError, RecursionError)   # o json aninhado demais levanta RecursionError, que não é ValueError
NAME_MAX, LABEL_MAX = 80, 300
DEMO = "cena de demonstração: nenhuma fonte real é lida"
SALT = secrets.token_bytes(16)
SALT_RE = re.compile(rb"[0-9a-f]{64}\n")


def default_census():
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(os.environ.get("ONION_CALLS_DIR") or os.path.join(state, "onion", "calls"), "decide-latest.tsv")


def salt_path():
    return os.path.join(os.path.dirname(default_census()), "call-id-salt")


def read_salt():
    """O sal do arquivo. ValueError diz por que ele não serve; FileNotFoundError, que ainda não existe."""
    try:
        fd = os.open(salt_path(), os.O_NOFOLLOW | os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    except FileNotFoundError:
        raise
    except OSError as exc:   # o symlink cai aqui (ELOOP)
        raise ValueError(f"não abre, ou é um link ({type(exc).__name__})")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != os.geteuid():
            raise ValueError("não é um arquivo comum do dono")
        if stat.S_IMODE(st.st_mode) & 0o177:
            raise ValueError("a permissão é mais aberta que 0600")
        raw = os.read(fd, 66)
    except OSError as exc:
        raise ValueError(f"não se lê ({type(exc).__name__})")
    finally:
        os.close(fd)
    if not SALT_RE.fullmatch(raw):
        raise ValueError("o conteúdo está fora da forma")
    return bytes.fromhex(raw.decode("ascii"))


def shared_salt():
    """O sal do servidor: o do arquivo, criado na primeira subida. Não deu, avisa no stderr e devolve o do processo.

    O arquivo nasce inteiro noutro nome, e o link dá o nome final sem sobrescrever: de duas cenas subindo juntas, uma cria e
    as duas leem o mesmo.
    """
    try:
        try:
            return read_salt()
        except FileNotFoundError:
            pass
        folder = os.path.dirname(salt_path())
        os.makedirs(folder, mode=0o700, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=folder, prefix=".call-id-salt-")   # o mkstemp já cria 0600
        try:
            with os.fdopen(fd, "wb") as fh:
                fh.write(secrets.token_hex(32).encode("ascii") + b"\n")
                fh.flush()
                os.fsync(fh.fileno())
            with contextlib.suppress(FileExistsError):
                os.link(tmp, salt_path())
        finally:
            os.unlink(tmp)
        return read_salt()
    except (OSError, ValueError) as exc:
        print(f"scene-calls: o sal guardado não serve: {exc if isinstance(exc, ValueError) else type(exc).__name__} "
              f"({salt_path()}); o # de cada pedido vale só até este servidor reiniciar", file=sys.stderr, flush=True)
        return SALT


def ask_dir():
    """O mesmo caminho que o maestro-ask.sh calcula: aqui só para saber se o registro existe."""
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("ONION_ASK_DIR") or os.path.join(state, "onion", "maestro-asks")


def closures():
    """As perguntas já fechadas, em ordem: (chave, pergunta, opções, resolução) de cada linha «fechada» do resolved.log. OSError se ele não se lê."""
    try:
        fd = os.open(os.path.join(ask_dir(), "resolved.log"), os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    except FileNotFoundError:
        return []
    with os.fdopen(fd, encoding="utf-8", errors="replace", newline="\n") as fh:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise OSError("not a regular file")
        rows = [ln.rstrip("\n").split("\t") for ln in fh]
    return [(r[2], r[4], r[6] if len(r) > 6 else "", r[5] if len(r) > 5 else "") for r in rows if len(r) > 4 and r[1] == "fechada"]


def ask_ref(key, question, closed, options=""):
    """O que identifica uma pergunta: a chave, o texto, quantas vezes a chave já tinha fechado e, se há, as opções estruturadas."""
    return json.dumps([key, question, closed] + ([options] if options else []))


def read_choices(raw):
    """{"options": [{key, label, effect}], "recommended"?, "card"?} da reserva, ou {} sem opções estruturadas.

    ValueError se fora da forma: quem julga é a régua do claim, no `list --options`, que manda `invalid` no lugar do JSON.
    """
    return json.loads(raw) if raw else {}


def wait_dir():
    """O mesmo caminho que o hook lib/session-waiting.py calcula."""
    state = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("ONION_SESSION_WAIT_DIR") or os.path.join(state, "onion", "session-waiting")


def clean(value, limit):
    """Texto de fora pronto para a tela: sem controle, NUL, marca invisível nem surrogate solto (que não vira UTF-8), e curto."""
    text = value[:limit] if isinstance(value, str) else ""
    return " ".join("".join(" " if unicodedata.category(c) in ("Cc", "Cf", "Cs", "Zl", "Zp") else c for c in text).split())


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
        run = subprocess.run(["bash", ASK_TOOL, *ASK_LIST], capture_output=True, timeout=10)
        rows = _rows(run.stdout.decode("utf-8"), ASK_HEADER) if run.returncode == 0 else None
        closed = collections.Counter(row[0] for row in closures())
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
        try:
            choices = read_choices(r["options"])
        except ValueError:
            bad += 1
            continue
        items.append({**choices, "kind": "ask", "ref": ask_ref(r["key"], r["question"], closed[r["key"]], r["options"]), "repo": r["key"].partition("#")[0], "since": r["since"], "state": state,
                      "label": clean(r["question"], LABEL_MAX) or clean(r["key"], LABEL_MAX)})   # a pergunta sem a chave: ela não diz nada a quem responde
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


def read_census(path, now, foreign=True):
    """(fonte, linhas `merge`, (veredito, "medidos/pedidos")) do último censo gravado; o terceiro é None se nada foi medido.

    `foreign` diz se quem lê só aproveita PR de outro repo: aí o censo que não pediu nenhum sai `degraded`.
    """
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
        return _source("merge", "unmeasured", "o censo de PRs ainda não foi gravado"), [], None
    except (OSError, UnicodeDecodeError):
        rows = None
    # a linha measure fecha o censo: sem ela o arquivo foi cortado, ou é de um censo sem --measure
    if not rows or rows[-1]["kind"] != "measure" or rows[-1]["ref"] != "merge":
        return _source("merge", "unmeasured", "o censo de PRs está fora do contrato ou cortado"), [], None
    done, scope = rows[-1]["state"], rows[-1]["label"]
    if done not in ("MEASURED", "PARTIAL") or not re.fullmatch(r"[0-9]{1,4}/[0-9]{1,4}", scope):
        return _source("merge", "unmeasured", "o censo não conseguiu medir os PRs"), [], None
    status, reason = ("measured" if done == "MEASURED" else "degraded"), "repos medidos: " + scope.replace("/", " de ")
    if foreign and int(scope.partition("/")[2]) < 2:   # só este repo: os PRs dele são da sessão, a medição não podia trazer item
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
    return _source("merge", status, reason, pulse._iso(st.st_mtime), age), merges, (done, scope)


MAESTRO_MERGES, FOREIGN = "maestro-merge-repos.txt", "foreign-repos.txt"
OWNER_NAME_RE = re.compile(r"(?!.*\.\.)(?!.*\.git$)[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9._-]+", re.I)   # a régua do baton-pulse.sh, sem o .git no fim


def list_lines(path):
    """As linhas de uma lista ao lado do censo, ou None se ela não existe. OSError ou ValueError se existe e não se lê."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    except FileNotFoundError:
        if os.path.lexists(path):   # link pendente: alguém pôs a lista ali
            raise ValueError("dangling link")
        return None
    try:
        raw = os.read(fd, 65537) if stat.S_ISREG(os.fstat(fd).st_mode) else None
    finally:
        os.close(fd)
    if raw is None or len(raw) > 65536:
        raise ValueError("not a list")
    return raw.decode("utf-8-sig").split("\n")


def maestro_repos(census, own=None):
    """(os repos cujo merge é do maestro, ou None se valem todos; o motivo; a lista tem defeito?) (SAC-1670).

    Um dono/nome por linha, ao lado do censo, `#` comenta. Na dúvida valem todos: uma linha torta podia ser qualquer repo, e
    o pedido a mais se vê na tela, o que falta não. O repo que o censo não pede (foreign-repos.txt), e que não é o próprio
    (`own`), nunca casaria um PR: é contado, e os outros valem.
    """
    folder, every = os.path.dirname(census), "todo PR verde de outro repo conta como pedido"
    try:
        lines = list_lines(os.path.join(folder, MAESTRO_MERGES))
    except (OSError, ValueError):
        return None, f"{MAESTRO_MERGES} não pôde ser lido: {every}", True
    if lines is None:
        return None, f"sem {MAESTRO_MERGES}, {every}", False
    lines = [re.sub(r"(^|\s)#.*$", "", ln).strip() for ln in lines]
    bad = sum(bool(ln) and not OWNER_NAME_RE.fullmatch(ln) for ln in lines)
    if bad:
        return None, f"{MAESTRO_MERGES} tem {bad} linha(s) fora da forma dono/nome: {every}", True
    his = {ln.lower() for ln in lines if ln}
    try:
        asked = list_lines(os.path.join(folder, FOREIGN))
    except (OSError, ValueError):
        return his, f"{FOREIGN} não pôde ser lido: {MAESTRO_MERGES} não foi conferido", True
    lost = 0 if asked is None else len(his - {"".join(ln.partition("#")[0].split()).lower() for ln in asked} - {(own or "").lower()})
    return his, f"{MAESTRO_MERGES} tem repo(s) que o censo não pede: {lost}" if lost else "", bool(lost)


def read_merges(path, now, own=None):
    """(fonte, itens crus) dos PRs do último censo que esperam o maestro. O PR fora da lista dele é contado no motivo."""
    source, merges, _ = read_census(path, now)
    if source["status"] == "unmeasured":
        return source, []
    items, (his, why, broken), others = [], maestro_repos(path, own), 0
    for r in merges:
        if r["actor"] != MAESTRO_ACTOR:
            continue
        if his is not None and r["ref"].rpartition("#")[0].lower() not in his:
            others += 1
            continue
        items.append({"kind": "merge", "ref": r["ref"], "repo": r["ref"].rpartition("#")[0].rpartition("/")[2],
                      "since": r["since"] if ISO_RE.fullmatch(r["since"]) else None, "state": "open", "label": clean(f"{r['ref']}: {r['label']}", LABEL_MAX)})
    if others:
        why = "; ".join(x for x in (f"PR(s) verde(s) de repo cujo merge não é do maestro, fora dos pedidos: {others}", why) if x)
    if broken and source["status"] == "measured":
        source["status"] = "degraded"
    source["reason"] = "; ".join(x for x in (source["reason"], why) if x)
    return source, items


def live_sessions(now, config=None):
    """(hora da leitura, sessões) do `claude agents --json`, ou None. `config` é outra pasta de config (CLAUDE_CONFIG_DIR). ONION_SESSIONS_CMD troca o comando (bancada).

    O comando roda num grupo de processos próprio: no tempo esgotado cai o grupo, porque um `claude` que seja um script
    deixaria os filhos dele vivos.
    """
    env = dict(os.environ, CLAUDE_CONFIG_DIR=config) if config else None
    cmd = os.environ.get("ONION_SESSIONS_CMD") or shutil.which("claude") or os.path.expanduser("~/.local/bin/claude")
    try:
        with subprocess.Popen([cmd, "agents", "--json"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, start_new_session=True, env=env) as proc:
            try:
                raw = proc.communicate(timeout=SESSIONS_TIMEOUT)[0]
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                return None
        rows = json.loads(raw.decode("utf-8")) if proc.returncode == 0 and len(raw) <= CENSUS_MAX else None
    except BAD_JSON:
        return None
    return (now, rows) if isinstance(rows, list) else None


def drop_dead(rows):
    """(as linhas sem as mortas, quantas não deu para julgar). O harness guarda por dias a de fundo `blocked` cujo processo já
    saiu, e ela não espera ninguém. Quem decide é a regra única da casa; pid ilegível, ou a regra ausente, não é resposta."""
    ask = [i for i, r in enumerate(rows) if isinstance(r, dict) and not r.get("status") and r.get("state") == "blocked"]
    if not ask:
        return rows, 0
    pids = [rows[i].get("pid") for i in ask]
    torn = {i for i, pid in zip(ask, pids) if pid is not None and not (type(pid) is int and pid > 0)}
    said, rc = [], 1
    try:
        p = subprocess.run(["bash", LIVENESS, "classify", "-"], capture_output=True, text=True, timeout=SESSIONS_TIMEOUT, input=json.dumps(
            [{"sessionId": f"n{i}", "kind": str(rows[i].get("kind")), "state": "blocked", "pid": pid} for i, pid in zip(ask, pids)]))
        said, rc = [ln.split("\t")[6:7] for ln in p.stdout.splitlines()], p.returncode
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    if rc or len(said) != len(ask) or any(s not in (["live"], ["dead"]) for s in said):
        torn = set(ask)
    out = torn | {i for i, s in zip(ask, said) if s == ["dead"]}
    return [r for i, r in enumerate(rows) if i not in out], len(torn)


def session_id(row):
    sid = row.get("sessionId") or row.get("id") if isinstance(row, dict) else None
    return sid if isinstance(sid, str) and sid else None


class SessionCache:
    """A lista de sessões para o servidor: lida em segundo plano, para um `claude` pendurado não segurar o pedido.

    Dentro de SESSIONS_TTL reaproveita. Vencida, dispara uma leitura (uma por vez) e responde com a anterior, com a hora
    dela. Só sem leitura, ou com ela acima de SESSIONS_KEEP, o pedido espera a nova, até SESSIONS_WAIT; não veio, é None.
    """

    def __init__(self, clock=time.monotonic, config=None):
        self.clock, self.lock, self.last, self.run, self.config = clock, threading.Lock(), None, None, config
        self.fails = 0   # leituras seguidas que falharam ou vieram com linha fora da forma

    def _read(self, started, done):
        value = None
        try:
            at = _dt.datetime.now(_dt.timezone.utc).timestamp()
            value = live_sessions(at, self.config) if self.config else live_sessions(at)
        finally:
            with self.lock:
                self.last, self.run = (started, value), None
                self.fails = 0 if value and all(map(session_id, value[1])) else self.fails + 1
            done.set()

    def _old(self, last, limit):
        return last is None or self.clock() - last[0] >= limit

    def __call__(self, now):
        with self.lock:
            if self.run is None and self._old(self.last, SESSIONS_RETRY if self.fails == 1 else SESSIONS_TTL):
                run = (self.clock(), threading.Event())
                threading.Thread(target=self._read, args=run, daemon=True).start()
                self.run = run
            last, run = self.last, self.run
        if run and self._old(last, SESSIONS_KEEP):
            run[1].wait(max(0, run[0] + SESSIONS_WAIT - self.clock()))
            with self.lock:
                last = self.last
        return None if self._old(last, SESSIONS_KEEP) else last[1]


def config_dirs():
    """As pastas de config declaradas, pela regra do baton-pulse.sh (BATON_CONFIG_DIRS, senão config-dirs.tsv), sem a padrão.

    OSError ou ValueError se a lista existe e não se lê.
    """
    if os.environ.get("BATON_CONFIG_DIRS"):
        lines = os.environ["BATON_CONFIG_DIRS"].split(":")
    else:
        try:
            fd = os.open(os.path.join(os.path.dirname(pulse.default_tsv()), "config-dirs.tsv"), os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
        except FileNotFoundError:
            return []
        try:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                raise OSError("not a regular file")
            lines = [ln.partition("\t")[0] for ln in os.read(fd, 65536).decode("utf-8").split("\n")]
        finally:
            os.close(fd)
    out, default = [], os.path.realpath(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"))
    for ln in lines:
        path = re.sub(r"(^|\s)#.*$", "", ln).strip()
        path = os.path.expanduser(path) if path == "~" or path.startswith("~/") else path
        if path and os.path.realpath(path) not in [default, *map(os.path.realpath, out)]:
            out.append(path)
    return out


def folder_label(path=None):
    """O nome da lista de uma pasta de config, como o pulso o escreve na coluna `source` da sessão."""
    if path is None:
        return "peers"
    return "peers@" + re.sub(r'^/home/[^/]+|^/root(?=/|$)', '~', os.path.realpath(path))   # a regra do `tilde` de lá


def folder_readable(path=None):
    """A pasta `sessions` se lê? Sem isso o `claude agents` devolve `[]` com rc 0, e a lista vazia passaria por «nenhuma»."""
    folder = os.path.join(path or os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "sessions")
    return os.path.isdir(folder) and os.access(folder, os.X_OK | os.R_OK)


class LiveStates:
    """O estado das sessões desta máquina para o /api/state (KG-vps-746): a lista padrão mais a de cada pasta declarada.

    A pasta sem leitura boa entra em `blind`, e as sessões dela seguem o retrato: nenhuma sai «ausente» por falha de leitura.
    Sem nenhuma lista boa, `unmeasured`. Enquanto a página pergunta, um fio renova as listas vencidas, para a mudança não esperar por dois pedidos.

    De cada lista ficam as duas últimas leituras. A sessão que faltou só na última segue com o estado e a hora da anterior, até
    pulse.LIVE_FRESH_S. Depois disso, ou sem leitura boa, ela vai em `lost`, com a hora em que foi vista, até a saída se confirmar.
    A leitura que falha não apaga a última boa, que vale até pulse.LIVE_FRESH_S; a pasta que não se lê é falha, não lista vazia.
    `settled` traz as listas com duas leituras próximas, as duas com alguém: só nelas faltar quer dizer que saiu. `empty` são
    as vazias. Quem saiu fica lembrado quando a lista deixa de estar em `settled`: `gone` traz a hora em que a saída de cada id se
    confirmou, e o repo dele, e `proved` a da última confirmação da lista e os ids que ela mostrava, ou mostrou depois. `whole` diz que todas as listas estão em `settled`.
    """

    WATCH = 30.0   # segundos sem pedido até o fio parar
    NEAR = 40.0    # duas leituras mais distantes que isto não são seguidas: ninguém perguntou no meio
    BUSY_KEEP = 7200.0

    def __init__(self, main, clock=time.monotonic, core=None):
        self.core = core   # o checkout da fonte: a sessão nele também atende pelo rótulo `core`, como no pulso
        self.main, self.clock, self.lock, self.dirs, self.asked, self.watching = main, clock, threading.Lock(), {}, None, False
        self.dirs_at = None   # quando a lista de pastas se leu pela última vez
        self.known = {}   # {lista: {id: (acompanhada sem buraco desde, vista com estado pela última vez, repo)}}
        self.gone, self.proved = {}, {}   # {lista: {id: (hora em que a saída se confirmou, repo)}}; {lista: (hora da última confirmação, ids vistos)}
        self.reads, self.busy = {}, {}   # {lista: [última, anterior]}, cada uma (hora, {id: [(estado, repo, (nome, pasta, é o core?))]}); {id: visto ocupado}

    def _caches(self, now):
        try:
            dirs = config_dirs()
        except (OSError, ValueError):
            if self.dirs_at is None or now - self.dirs_at > pulse.LIVE_FRESH_S:
                raise
            dirs = None
        with self.lock:
            if dirs is not None:
                self.dirs, self.dirs_at = {d: self.dirs.get(d) or SessionCache(self.clock, d) for d in dirs}, now
            return [(None, self.main), *self.dirs.items()]

    def _take(self, path, cache, now):
        """A última leitura boa da lista e a anterior, se próxima; ou (None, o motivo) se a de agora falhou e a boa venceu."""
        take, why = self._read(path, cache, now)
        if take and now - take[0][0] > pulse.LIVE_FRESH_S:
            take, why = None, "uma lista de sessões vivas venceu"
        if take is None:
            with self.lock:
                last = self.reads.get(path)
            if last and now - last[0][0] <= pulse.LIVE_FRESH_S:
                return list(last), ""
        return take, why

    def _read(self, path, cache, now):
        which = "a lista de sessões vivas" if path is None else "a lista de sessões de uma pasta de config declarada"
        got = cache(now) if folder_readable(path) else None
        if got is None:
            return None, which + " não pôde ser lida"
        seen = {}
        for r in got[1]:
            sid = session_id(r)
            if sid is None:
                return None, which + " tem linha fora da forma"
            status = r.get("status")
            if not status and r.get("state") in BG_ENDED:
                continue   # de fundo, terminada: a lista a guarda, mas ela já não está aberta (SAC-1670)
            name, cwd = (x if isinstance(x, str) else "" for x in (r.get("name"), r.get("cwd")))
            real = os.path.realpath(cwd) if os.path.isabs(cwd) and "\0" not in cwd else ""
            seen.setdefault(sid, []).append((status if status in LIVE_STATUS else None, repo_of(r.get("cwd")), (name, real, bool(real) and real == self.core)))
        with self.lock:
            last = self.reads.get(path)
            if not last or got[0] > last[0][0]:
                near = last and got[0] - last[0][0] <= self.NEAR
                known, prev = self.known.get(path, {}), last[0] if last else (0, {})
                last = self.reads[path] = [(got[0], seen), last[0] if near else None]
                gone, proved = self.gone.get(path, {}), self.proved.get(path)
                if near and seen and prev[1]:   # faltou nas duas: saiu
                    proved = (got[0], {*seen, *prev[1]})
                    gone = {**gone, **{sid: (got[0], k[2]) for sid, k in known.items() if sid not in proved[1]}}
                    known = {sid: k for sid, k in known.items() if sid in proved[1]}
                elif proved:
                    proved = (proved[0], proved[1] | set(seen))
                self.gone[path] = {sid: g for sid, g in gone.items() if sid not in seen and got[0] - g[0] < self.BUSY_KEEP}
                if proved:
                    self.proved[path] = proved
                self.known[path] = {sid: k for sid, k in known.items() if got[0] - k[1] < self.BUSY_KEEP}
                for sid, xs in seen.items():
                    if any(x[0] for x in xs):
                        k = known.get(sid)
                        whole = k and k[1] == prev[0] and got[0] - prev[0] <= pulse.LIVE_FRESH_S
                        self.known[path][sid] = (k[0] if whole else got[0], got[0], next((x[1] for x in xs if x[1]), ""))
                self.busy = {k: t for k, t in self.busy.items() if got[0] - t < self.BUSY_KEEP}
                self.busy.update({sid: got[0] for sid, xs in seen.items() if any(x[0] == "busy" for x in xs)})
            return list(last), ""

    def _watch(self):
        try:
            while self.clock() - self.asked < self.WATCH:
                time.sleep(1)
                now = _dt.datetime.now(_dt.timezone.utc).timestamp()
                for path, cache in self._caches(now):
                    self._take(path, cache, now)
        except (OSError, ValueError):   # a lista de pastas deixou de se ler: o próximo pedido diz e religa
            pass
        finally:
            self.watching = False

    def _since(self):
        """{id: desde quando a lista a acompanha sem buraco}. Sob a trava: o fio que renova pode acrescentar uma lista."""
        out = {}
        with self.lock:
            for k in self.known.values():
                for sid, (since, _ts, _repo) in k.items():
                    out[sid] = max(since, out.get(sid, since))
        return out

    def _left(self):
        """O que se sabe de quem saiu, pelo nome da lista."""
        with self.lock:
            return {"gone": {folder_label(p): dict(g) for p, g in self.gone.items()}, "proved": {folder_label(p): x for p, x in self.proved.items()}}

    def _lost(self, paths, rows):
        """{id: {repo, ts}} das sessões já vistas com estado que nenhuma leitura que vale mostra, e que não se sabe se saíram.
        Sem `paths`, as de todas as listas."""
        shown, out = {r["ref"] for r in rows if r["status"]}, {}
        with self.lock:
            for path in list(self.known) if paths is None else paths:
                for sid, (_since, ts, repo) in self.known.get(path, {}).items():
                    if sid not in shown and ts > out.get(sid, {"ts": 0})["ts"]:
                        out[sid] = {"repo": repo, "ts": ts}
        return out

    def __call__(self, now):
        self.asked, out = self.clock(), {"status": "unmeasured", "at": None, "age_s": None, "reason": "", "ts": None, "rows": [],
                                         "settled": set(), "empty": set(), "blind": set(), "lost": {}, "gone": {}, "proved": {}, "whole": False}
        try:
            caches = self._caches(now)
        except (OSError, ValueError):
            return dict(out, reason="as pastas de config declaradas não puderam ser lidas", lost=self._lost(None, []), **self._left())
        with self.lock:
            start, self.watching = not self.watching, True
        if start:
            threading.Thread(target=self._watch, daemon=True).start()
        takes, blind, whys = {}, set(), []
        for path, cache in caches:
            take, why = self._take(path, cache, now)
            if take is None:
                blind.add(folder_label(path))
                whys.append(why)
            else:
                takes[path] = take
        if not takes:
            return dict(out, reason=whys[0], blind=blind, lost=self._lost(dict(caches), []), **self._left())
        merged, since = {}, self._since()
        for turn in (0, 1):   # primeiro o que as leituras de agora mostram; depois quem faltou só nelas
            found = {}
            for take in takes.values():
                for sid, xs in (take[turn][1] if take[turn] and now - take[turn][0] <= pulse.LIVE_FRESH_S else {}).items():
                    if sid not in merged:
                        found.setdefault(sid, []).extend((*x, take[turn][0]) for x in xs)
            for sid, xs in found.items():   # o mesmo id em duas linhas: vale o estado dito, e na contradição não se escolhe
                known = {x[:2] for x in xs if x[0]}
                status = known.pop()[0] if len({x[0] for x in known}) == 1 else None
                merged[sid] = {"ref": sid, "status": status, "repo": next((x[1] for x in xs if x[1] and x[0] == status), "") or next((x[1] for x in xs if x[1]), ""),
                               "ts": min(x[-1] for x in xs), "who": {x[2] for x in xs}, "busy_ts": self.busy.get(sid),
                               "since": since.get(sid)}
        at = min(take[0][0] for take in takes.values())
        settled = {p for p, take in takes.items() if take[1] and take[0][1] and take[1][1]}
        return {"status": "measured", "whole": len(settled) == len(caches), "at": pulse._iso(at), "age_s": max(0, int(now - at)), "reason": "", "ts": at, "rows": list(merged.values()),
                "lost": self._lost(dict(caches), merged.values()), **self._left(),
                "settled": set(map(folder_label, settled)), "blind": blind, "empty": {folder_label(p) for p, take in takes.items() if not take[0][1]}}


def read_wait(sid):
    """O registro de uma sessão, ou None se falta ou está fora da forma."""
    if not isinstance(sid, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,63}", sid):
        return None
    try:
        fd = os.open(os.path.join(wait_dir(), sid + ".json"), os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW | os.O_CLOEXEC)
        try:   # o fdopen de uma pasta levanta erro e não fecha o descritor: quem abriu fecha
            rec = json.loads(os.read(fd, 65536).decode("utf-8")) if stat.S_ISREG(os.fstat(fd).st_mode) else None
        finally:
            os.close(fd)
    except BAD_JSON:
        return None
    if not isinstance(rec, dict) or rec.get("v") != 1 or rec.get("session_id") != sid or not isinstance(rec.get("waiting"), bool):
        return None
    if rec["waiting"] and not (isinstance(rec.get("reason"), str) and rec["reason"] in WAIT_REASONS
                               and isinstance(rec.get("since"), str) and ISO_RE.fullmatch(rec["since"])):
        return None
    return rec


def repo_of(cwd):
    """O nome do checkout principal que contém a pasta (a worktree aponta para ele), ou "" se não há ou não se leu."""
    return repo_read(cwd) or ""


def repo_read(cwd):
    """O mesmo que o repo_of, com None no lugar do "" quando a pasta não é de git, mas o `.git` dela não se leu."""
    path = cwd if isinstance(cwd, str) and os.path.isabs(cwd) and len(cwd) <= 4096 else "/"
    while path != os.path.dirname(path):
        git = os.path.join(path, ".git")
        if os.path.isdir(git):
            return os.path.basename(path)
        if os.path.isfile(git):
            try:
                with open(git, encoding="utf-8") as fh:
                    target = fh.read(4096).partition("gitdir:")[2].strip()
            except (OSError, ValueError):
                return None
            return os.path.basename(target.partition("/.git/")[0]) if "/.git/" in target else os.path.basename(path)
        path = os.path.dirname(path)
    return ""


def knows_state(row):
    """O estado da linha do `claude agents` é um dos que a doc lista? A que não tem `status` é a de fundo, e vale o `state`."""
    return row.get("status") in LIVE_STATUS if row.get("status") else row.get("state") in BG_STATES


def asking(rec):
    """O registro do hook diz que a sessão pediu algo? Parada no prompt não é pedido."""
    return bool(rec and rec["waiting"] and rec["reason"] != "idle_input")


def wait_state(row, rec):
    """A régua única do «espera você», para a mesa e para o recado da outra máquina (ops, core-only): `open` espera,
    `unconfirmed` é dúvida, None não espera. `row` já passou por drop_dead e knows_state; `rec` é o read_wait dela."""
    status, asks = row.get("status"), asking(rec)
    if status == "waiting" or row.get("state") == "blocked":
        # «dialog open» pode ser um menu que a própria pessoa abriu
        return "unconfirmed" if row.get("waitingFor") == "dialog open" and not asks else "open"
    return "unconfirmed" if asks and status != "idle" else None


def explain_wait(row, rec, repo, state):
    """O `wait` do item: o que a sessão espera, em português simples (KG-vps-861).

    Nenhuma fonte da cena traz o comando nem a pergunta, e o `waitingFor` cru não passa: toda frase é daqui, e de fora só entra
    o nome do repo, limpo. A lista manda, porque é de agora; o registro só decide quando ela não diz o motivo ou diz só que há
    um menu, porque o dele é o da espera mais antiga. Valor que não se conhece é `unknown`, mesmo com registro.
    `state` é o do wait_state, a régua única da espera. Sem ela confirmada, ou com o motivo só do registro, sai a ressalva e
    não sai opção: um pedido velho não se oferece a quem vai responder.
    """
    told = row.get("waitingFor")
    kind = WAIT_KINDS.get(told, "unknown") if isinstance(told, str) and told else None
    recorded = kind in (None, "dialog") and asking(rec)
    if recorded:
        kind = rec["reason"]
    kind = kind or "unknown"
    why = WAIT_MAYBE_OVER if state != "open" and asking(rec) else WAIT_OLD_CAUSE if recorded else None
    name = clean(repo, NAME_MAX)
    whose = f"da sessão {name}" if name.strip(". ") else "da sessão"   # o repo_of de um submódulo pode dar «..»
    return {"kind": kind,
            "what": WAIT_SANDBOX if told == "sandbox request" else WAIT_WHAT[kind],
            "why": why,
            "options": copy.deepcopy(WAIT_OPTIONS) if kind == "permission" and not why else None,
            "where": f"no painel do `claude agents`: escolha a linha {whose} e abra com a seta para a direita" if row.get("kind") == "background" else f"no terminal {whose}"}


def read_sessions(now, reader=None):
    """(fonte, itens crus) das sessões vivas desta máquina.

    O `claude agents` manda no «espera agora»; o registro do hook dá o desde quando e o motivo, e sem ele o item sai com
    `since` nulo. Quando o registro diz que espera e a lista diz `busy`, o item sai `unconfirmed` e a fonte `degraded`: a
    permissão já dada a um comando longo tem essa cara. Com a lista em `idle` não sai item, mas a fonte fica `degraded`: pode
    ser resto, ou um subagente de fundo que ainda espera.
    """
    live = (reader or live_sessions)(now)
    if live is None:
        return _source("session", "unmeasured", "a lista de sessões vivas não pôde ser lida"), []
    at, rows = live
    rows, unknown = drop_dead(rows)
    items, alive, missing, parked, clash, rest = [], 0, 0, 0, 0, 0
    for r in rows:
        if not isinstance(r, dict):
            unknown += 1
            continue
        status, blocked = r.get("status"), r.get("state") == "blocked"
        unknown += not knows_state(r)
        if not status and not blocked:
            continue   # sem processo e sem espera: não é sessão viva
        rec = read_wait(r.get("sessionId"))
        if status:
            alive += 1
            missing += rec is None
        asks, state = asking(rec), wait_state(r, rec)
        clash += state is not None and status != "waiting" and not blocked
        if state is None:
            rest += asks
            parked += bool(rec and rec["waiting"] and status == "idle" and not asks)
            continue
        repo = repo_of(r.get("cwd"))
        why = WAIT_REASONS[rec["reason"]] if asks else clean(r.get("waitingFor"), NAME_MAX) or "sem motivo publicado"
        items.append({"kind": "session", "ref": str(r.get("sessionId") or r.get("id") or r.get("pid")), "repo": repo,
                      "since": rec["since"] if asks else None, "state": state, "wait": explain_wait(r, rec, repo, state),
                      "label": f"{clean(r.get('name'), NAME_MAX) or clean(repo, NAME_MAX) or 'sessão'}: {why}"})
    reason = f"sessões vivas: {alive}"
    if missing:
        reason += f"; sem registro legível do sinal: {missing}"
    if unknown:
        reason += f"; com estado que não conheço: {unknown}"
    if clash:
        reason += f"; registro diz que espera e a lista não: {clash}"
    if rest:
        reason += f"; registro diz que espera e a lista diz parada no prompt: {rest}"
    if parked:
        reason += f"; paradas no prompt, que não contam como chamada: {parked}"
    return _source("session", "degraded" if unknown or clash or rest else "measured", reason, pulse._iso(at), max(0, int(now - at))), items


WAITS_KEYS = {"v", "kind", "measured_at", "sessions", "asks"}


def read_waits(machine, now, path=None):
    """(fonte session, fonte ask, itens crus) do recado de outra máquina (`<máquina>.waits.json`, ao lado do retrato dela; SAC-1688).

    Ausente, fora da forma, com hora do futuro ou com null é não medida, nunca zero. O velho segue na lista como `unconfirmed`, e
    não acende posto. A hora é a que o recado diz, conferida contra o relógio daqui. A pasta é de um usuário menos confiável
    do que quem roda a cena: a forma é conferida de novo, e nada do conteúdo sai no motivo.
    """
    def gone(why):
        return _source("session", "unmeasured", why, machine=machine), _source("ask", "unmeasured", why, machine=machine), []
    base = path or pulse.machine_tsv(machine)
    if base is None:   # sem isto leria um .waits.json da pasta corrente
        return gone("o nome da outra máquina não serve")
    path = path or os.path.splitext(base)[0] + ".waits.json"
    try:
        d = json.loads(pulse._read_remote(path)[0].decode("utf-8"))
    except FileNotFoundError:
        return gone("esta fonte não chega da outra máquina")
    except BAD_JSON:
        return gone("o recado da outra máquina não pôde ser lido")
    rows, asks = (d.get("sessions"), d.get("asks")) if isinstance(d, dict) else (None, None)
    if not isinstance(d, dict) or set(d) != WAITS_KEYS or d["kind"] != "waits" or type(d["v"]) is not int or d["v"] != 1 \
            or type(d["measured_at"]) is not int or d["measured_at"] < 0 \
            or not (asks is None or type(asks) is int and 0 <= asks <= 100) or not (rows is None or isinstance(rows, list) and len(rows) <= 50) \
            or any(not isinstance(r, dict) or set(r) != {"repo", "waiting"} or type(r["waiting"]) is not bool
                   or not isinstance(r["repo"], str) or not re.fullmatch(r"[A-Za-z0-9._-]{1,64}", r["repo"]) for r in rows or []):
        return gone("o recado da outra máquina está fora da forma")
    ran = int(now - d["measured_at"])
    if ran < -pulse.CLOCK_SKEW_S:
        return gone("o recado da outra máquina tem hora do futuro")
    at, age, old = pulse._iso(d["measured_at"]), max(0, ran), ran > pulse.DEFAULT_STALE_AFTER
    out, items, state = [], [], "unconfirmed" if old else "open"
    for kind, told, why in (("session", rows, "só as sessões dos repos liberados"), ("ask", asks, "só o número; o texto fica na outra máquina")):
        if told is None:
            out.append(_source(kind, "unmeasured", "a outra máquina não conseguiu ler esta fonte", at, age, machine))
        else:
            out.append(_source(kind, "stale" if old else "measured", why + ("; o recado está velho" if old else ""), at, age, machine))
    waiting = collections.Counter(r["repo"] for r in rows or [] if r["waiting"])
    for repo, n in sorted(waiting.items()):
        items += [{"kind": "session", "ref": f"{machine}|{repo}|{i}", "repo": repo, "since": None, "state": state,
                   "label": f"{repo}: uma sessão espera você"} for i in range(n)]
    items += [{"kind": "ask", "ref": f"{machine}|ask|{i}", "repo": "", "since": None, "state": state,
               "label": "Pergunta aberta na outra máquina, com o texto só lá"} for i in range(asks or 0)]
    return out[0], out[1], [dict(i, machine=machine) for i in items]


def far_seat(machine, repo, scene, result):
    """(posto, ids dos atores) do repo na OUTRA máquina; (None, []) sem posto ou com mais de um. O do discover traz `--` no id."""
    srcs, found = scene.get("sources") or {}, set()
    for a in scene.get("actors") or []:
        b = a.get("binding") or {}
        if b.get("kind") == "session" and (b.get("match") or {}).get("repo") == repo and (srcs.get(b.get("source")) or {}).get("machine") == machine:
            found.add((a.get("station"), a.get("id")))
    for a in (result or {}).get("actors") or []:
        if a.get("discovered") and a["station"].endswith(f"/{pulse._slug(repo)}--{pulse._slug(machine)}"):
            found.add((a["station"], a["id"]))
    return (next(iter(found))[0], sorted(f[1] for f in found)) if repo and len({f[0] for f in found}) == 1 else (None, [])


def places_of(repo, scene, result):
    """{(posto, declarado à mão?, id do ator)} do repo DESTA máquina."""
    srcs, found = scene.get("sources") or {}, set()
    for a in scene.get("actors") or []:
        b = a.get("binding") or {}
        m = b.get("match") or {}
        if b.get("kind") == "session" and m.get("repo") == repo and (srcs.get(b.get("source")) or {}).get("machine") is None \
                and m.get("host") in (None, "", pulse.this_host()):
            found.add((a.get("station"), True, a.get("id")))
    for a in (result or {}).get("actors") or []:
        title = f"Sessão {repo}"
        if a.get("discovered") and "--" not in a["station"] and (a["title"] == title or a["title"].startswith(title + " · ")):
            found.add((a["station"], False, a["id"]))
    return found


def seat_of(repo, scene, result, operator):
    """(posto, ids dos atores do repo nele) DESTA máquina, ou (None, []) sem posto ou com mais de um. O do discover só sai ao operador."""
    found = places_of(repo, scene, result) if repo else set()
    if len({f[:2] for f in found}) != 1:
        return None, []
    station, declared, _ = next(iter(found))
    return (station, [f[2] for f in found]) if declared or operator else (None, [])


def call_id(salt, kind, ref, public=False):
    return hmac.new(salt, f"{'public|' if public else ''}{kind}|{ref}".encode("utf-8", "surrogatepass"), hashlib.sha256).hexdigest()[:16]


def unmeasured(reason):
    return {"sources": [_source(k, "unmeasured", reason) for k in ("session", "ask", "merge")], "items": []}


def project(scene, result=None, census=None, now=None, operator=False, demo=False, salt=SALT, asks_reader=None, sessions_reader=None,
            seats=None, own=None, waits_reader=None):
    """O bloco `calls`. `own` é o dono/nome deste repo, que o censo nunca pede como de fora. Em `seats` (um conjunto de quem chama) entram os ids dos atores com pedido ABERTO de fonte atual, para o light()."""
    now = now if now is not None else _dt.datetime.now(_dt.timezone.utc).timestamp()
    if demo:
        return unmeasured(DEMO)
    asks, ask_items = (asks_reader or read_asks)(now)
    merges, merge_items = read_merges(census or default_census(), now, own)
    sessions, session_items = read_sessions(now, sessions_reader)
    sources = [sessions, asks, merges]
    # as sessões e as perguntas de outra máquina vêm do recado dela, e só na visão do operador; sem ele, cada classe é dita não
    # medida, e a tela não pode afirmar o vazio. O merge não tem linha por máquina: o PR mora no GitHub, e a do censo daqui, sem máquina, vale para todas (SAC-1688)
    remote = sorted({s["machine"] for s in (scene.get("sources") or {}).values() if s.get("machine") is not None})
    far_items = []
    for i, name in enumerate(remote, 1):
        told = (waits_reader or read_waits)(name, now) if operator else None
        if told:
            s, a, more = told
            sources, far_items = sources + [s, a], far_items + more
            continue
        sources += [_source(k, "unmeasured", "esta fonte não chega da outra máquina",
                            machine=f"machine-{i}") for k in ("session", "ask")]
    fresh = {s["kind"] for s in (sessions, asks, merges) if s["status"] in ("measured", "degraded")}
    by_id = {a["id"]: a for a in (result or {}).get("actors") or []}
    items = []
    for it in session_items + ask_items + merge_items + far_items:
        far = it.get("machine")
        station, ids = far_seat(far, it["repo"], scene, result) if far else seat_of(it["repo"], scene, result, operator)
        if seats is not None and (far or it["kind"] in fresh) and it["state"] == "open":
            here = [i for i in by_id if i in ids]   # um ator por pedido: o primeiro do repo com sessão viva
            seats.update([next((i for i in here if by_id[i].get("class") not in (None, "UNREACHABLE")), here[0])] if here else [])
        out = {"id": call_id(salt, it["kind"], it["ref"], public=not operator),
               "kind": it["kind"], "station": station,
               "since": it["since"], "state": it["state"]}
        if operator:
            out["label"] = it["label"]
            out.update({k: it[k] for k in ("options", "recommended", "card") if k in it})   # só a pergunta com opções estruturadas os tem (SAC-1691)
            if "wait" in it:   # só a sessão desta máquina o tem (KG-vps-861)
                out["wait"] = it["wait"]
        elif it["kind"] == "merge" and it["since"]:
            out["since"] = it["since"][:14] + "00:00Z"
        items.append(out)
    return {"sources": sources, "items": items}


# O que o posto com pedido aberto diz. Uma frase só, sem tipo, repo, número nem texto do pedido: ela sai também na visão pública.
OWNER_ASK = {"sentence": "Precisa de você: há um pedido aberto", "attention": True, "needs_you": True,
             "next": {"who": "you", "kind": "call", "label": "Responder ao pedido"},
             "visual": {"pose": "wave", "color": "#3FBF6F", "badge": "attention"}}


def light(result, seats):
    """Acende os atores de `seats`, os que têm pedido aberto: numa cena válida, o único caminho para `needs_you` (KG-vps-634).

    O `state` e a classe medida ficam como estão: muda só o que o posto pede.
    """
    for actor in result.get("actors") or []:
        if actor["id"] in seats:
            for field in ("attention", "needs_you"):
                result[field] = result.get(field, 0) + 1
            actor.update(copy.deepcopy(OWNER_ASK))


def signature(calls):
    """O que muda a revisão do /api/state: tudo, menos a idade e a hora da pergunta e da sessão (lidas na hora, mudariam sempre)
    e a ordem dos itens, que segue a de quem publicou a lista."""
    src = [{k: v for k, v in s.items() if k != "age_s" and not (k == "at" and s["kind"] in ("ask", "session"))} for s in calls["sources"]]
    return json.dumps([src, sorted(calls["items"], key=lambda i: (i["id"], i["state"], i["since"] or ""))], ensure_ascii=False, sort_keys=True)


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
    import scene_work   # só aqui: ele importa este módulo
    print(json.dumps(project(scene, result, census, operator=operator, own=scene_work.Core().slug), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
