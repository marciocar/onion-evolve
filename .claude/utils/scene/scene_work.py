#!/usr/bin/env python3
"""scene_work.py: o bloco `work` da cena, o trabalho real de cada posto, com fonte e idade (KG-vps-744, fatia 1).

Uso:
  python3 -I scene_work.py <cena.yaml> [--calls <censo.tsv>] [--tsv <pulse-latest.tsv>] [--repo <checkout do core>] [--operator]

Projeta três fontes locais, uma por tipo, sem chamar o `gh` nem a rede (no servidor do operador, o scene_live.py adianta a leitura):
  card        os dois caches que o baton-pulse.sh grava do task manager: backlog-cache-<repo>.json (só os prontos) e
              wip-cache-<repo>.json (só os em andamento), mais os cards da queda por cota que ainda não subiram
              (`quota-fallback.py local.pending`). O <repo> do nome sai do git common dir do checkout do core;
  pr          o último censo do decide-census.sh, com PR de qualquer responsável (o bloco calls só leva os do maestro);
  merge       `git log` de origin/main no checkout de cada posto, SEM fetch: a hora da fonte é a da atualização mais antiga entre os postos em dia. O
              caminho sai do leitor de posse (ownership.sh list), o mesmo que o pulso usa, mais o checkout do core.

Saída: {"sources": [...], "items": [...], "totals": {...}, "counted_at": {...}}, na forma de schema/scene-work.v1.schema.json. As regras:
  - fonte ausente, ilegível ou de forma desconhecida é `unmeasured`, sem item; velha é `stale` e mantém os itens; lida em
    parte é `degraded`. O card soma duas leituras e leva o pior status delas: com uma só, sai `unmeasured`, com os itens
    da que foi lida e os totais em null. No merge, o posto cujo origin/main não foi atualizado há pouco degrada a fonte, é nomeado no motivo
    e fica com o total em null; todos atrasados a deixam `stale`;
  - total que não pôde ser medido é null, nunca 0. Lista cortada no teto, falha do provider ou do armazém local, repo que o
    censo não mediu e commit comum em origin/main sem número de PR (não dá para saber se veio de um) deixam o total em null;
  - `ref` é o id do card, ou a URL https do PR; o commit de merge sem PR leva o sha curto. O PR sem URL conhecida não entra;
  - `since` é desde quando o item está naquele estado. A fonte não guarda isso para o card pronto nem para o PR aberto: sai
    null, e o motivo diz. O censo também não diz se o PR é rascunho: sai `open`. Estado que não conheço não vira item;
  - o PR de repo sem posto vai ao posto da sessão dona registrada (ownership.sh); os outros itens, só ao posto do repo;
  - um repo conta num posto só. Com posto aqui e em outra máquina, vale o daqui, e `counted_at` leva o ator de lá ao daqui; só com
    posto em outra máquina, vale esse, com o que as fontes DESTA máquina sabem do repo (`machine` null é quem mediu);
  - item sem posto nesta cena não entra: é contado no `reason` da fonte;
  - o dono do card é o prefixo do título («[a/b]» vale para os dois) e o rótulo do posto segue a regra do pulso
    (owners.tsv, senão o nome do repo com e sem `onion-`, e `core` no checkout da fonte), mais os `owner_labels` que o
    ator declara na cena. «Pronto» também é o do pulso;
  - card local com o uuid, o id ou o título de um card do provider já subiu, e não conta duas vezes;
  - o card que uma sessão VIVA declarou (work_now.py, SAC-1692) sai no posto dela, em andamento, com o `since` da declaração, e
    deixa o posto do dono do título; em dois postos, sai nos dois. Viva é o que o session-liveness.sh diz. `declared.items` traz
    {id do item: {since}}. O card que já não está aberto não sai; o que não se conhece sai com a ref no lugar do título. A
    declaração sem renovação há mais de 24 h venceu: não é trabalho em curso, e o card fica com o dono do título.
    `declared.seats` diz, por ator com sessão viva nesta máquina, `declared` (há uma em dia), `unmeasured` (faltou ler uma lista de
    sessões ou um registro), `expired` (só há vencida) ou `undeclared` (sem card declarado). Nunca se adivinha por ramo, pasta ou ciclo. Fica num campo próprio, e não no item, porque quem lê recusa item com campo que não conhece;
  - a visão pública é o PADRÃO: sem item, sem total, e nenhuma fonte é lida. Só `--operator` leva o conteúdo;
  - a lista única dos cards abertos (`card_list`, SAC-1696) sai da mesma leitura e da mesma regra de posto, sem o corte por posto.
    Cada card leva `stage`, a etapa do ciclo (`cycle_stage`, SAC-1704), quando há ciclo gravado e ele se lê; senão o campo não sai.
  - as entregas de hoje (`deliveries`, SAC-1704) saem do mesmo `git log`, sem o corte por posto e sem o GitHub.
  - o histórico das etapas (`stage_history`, SAC-1705) sai dos mesmos ciclos gravados: cada etapa aceita nos últimos 14 dias, por casa, também
    a do card já fechado. Casa sem ciclo gravado é `unmeasured`, e arquivo que não se lê é contado.

Só leitura. Códigos de saída: 0 projetado (o JSON diz o que não foi medido) · 2 uso, ou cena ilegível ou inválida.
"""
import copy
import datetime as _dt
import functools
import glob
import hashlib
import importlib.util
import json
import os
import re
import signal
import stat
import subprocess
import sys
import threading
import time
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import adapter_baton_pulse as pulse  # noqa: E402
import scene_calls as calls  # noqa: E402
import scene_lint  # noqa: E402

OWNERSHIP = os.path.join(HERE, "..", "orchestration", "ownership.sh")
QUOTA_FALLBACK = os.path.join(HERE, "..", "task-manager", "quota-fallback.py")
WORK_NOW = os.path.join(HERE, "..", "task-manager", "work_now.py")
BATON_PULSE = os.path.join(HERE, "..", "..", "validation", "baton-pulse.sh")
LIVENESS = os.path.join(HERE, "..", "orchestration", "session-liveness.sh")
ENV_CHECK = os.path.join(HERE, "..", "task-manager", "env-check.sh")
CARD_HOSTS = {"linear": "linear.app", "clickup": "app.clickup.com"}   # onde mora o card de cada provider que lista cards
URL_MAX = 500
SOON_S, SOON_WAIT = 2.0, 0.15   # segundos: a lista única relê as sessões vivas depois do 1º, e espera a primeira leitura até o 2º
LANES = ("in_progress", "ready", "waiting")
# As réguas do engineer-cycle.sh, com os nomes do `describe-json` dele; a bancada compara. Mudou lá, muda aqui e no schema no mesmo PR.
CYCLE_PATHS = {
    "full": ("collect", "refine", "start", "task", "validate-task", "work", "task-check", "pre-pr", "pr", "done"),
    "legacy": ("collect", "refine", "start", "task", "validate-task", "task-check", "pre-pr", "pr", "done"),
    "light": ("collect", "pre-pr", "pr", "done"),
}
_clean = functools.lru_cache(8192)(calls.clean)   # a lista única limpa centenas de títulos a cada pedido, quase sempre os mesmos
KINDS = ("card", "pr", "merge")
READY_MAX = MERGED_MAX = 3    # por posto; o total diz o resto
DAY_S = 86400
HISTORY_DAYS = 14             # o histórico das etapas (SAC-1705)
FILE_MAX = 16 * 1024 * 1024
REF_MAX = 200
LOG_MAX = 500                 # commits por repo nas 24 h; no teto, o total do repo é null
GH_PAGE = 100                 # o decide-census.sh lê até 100 PRs por repo: no teto, pode haver mais
SLOW_TTL = 60.0               # segundos entre leituras em segundo plano (medido em 2026-12-26: o local.pending leva 1,4 s)
CORE_STORE_S = 60.0           # prazo do armazém do core em segundo plano: com a máquina cheia, a leitura já levou 28 s
SLOW_KEEP = 300.0             # leitura mais velha que isto não responde mais
PUBLIC = "não é levada à visão pública"
PENDING = "a primeira leitura ainda está em curso"
FAILED = "a última leitura falhou"
EXPIRED = "a última leitura já não vale, e a nova não terminou"
LIVE_SLACK = 120.0            # a leitura do GitHub só cede à do pulso ou do git quando esta é mais nova por mais que isto: a hora do
                              # censo é a do fim dele, e o repo pode ter sido lido bem antes
CARD_SLACK = 30.0             # o mesmo para o cache de card: o teto do `tm.sh item.list` no pulso
STORE = re.compile(r"(.+)-[0-9a-f]{8}", re.ASCII)   # a pasta que o quota-fallback.py dá ao armazém de cada repo: <repo>-<8 do sha256 do git common dir>
LABELS_SHOWN = 8              # rótulos sem posto nomeados no motivo

# As quatro linhas abaixo são as do baton-pulse.sh, letra por letra; a bancada compara. Mudou lá, muda aqui no mesmo PR.
BL_PREFIX = re.compile(r'^\s*\[([A-Za-z0-9_./, -]+)\]')
BL_READY_TYPES = ('backlog', 'unstarted', 'triage')
WAIT_TITLE = re.compile(r'·\s*maestro\b|bloqueado (?:no|por)\b|\baguard(?:a|am|amos|ando|ar)\b|\besperando\b|janela\s+de\s+observa[cç][aã]o', re.I)
WAIT_DECL = re.compile(r'^\s*(?:[-*]\s*)?(?:aguarda|espera|bloqueado (?:no|por)[^:\n]*|pr[ée]-?registro|janela\s+de\s+observa[cç][aã]o|gatilho)\s*:', re.I | re.M)

MERGE_PR = re.compile(r"Merge pull request #([0-9]{1,9}) from (\S*)")
BRASILIA = _dt.timezone(_dt.timedelta(hours=-3))   # o dia das entregas, qualquer que seja o fuso da batuta
CLOSED_TYPES = ("completed", "canceled")
REMOTE = re.compile(r"(?:https?://(?:[^/@]*@)?|ssh://git@|git@)github\.com[:/]([\w.-]+/[\w.-]+?)(?:\.git)?/?", re.ASCII)
PR_REF = re.compile(r"([\w.-]+/[\w.-]+)#([0-9]{1,9})", re.ASCII)
SQUASH_PR = re.compile(r"(.*\S)\s+\(#([0-9]{1,9})\)")


def _source(kind, status, reason="", at=None, age_s=None):
    return {"kind": kind, "machine": None, "status": status, "at": at, "age_s": age_s, "reason": reason}


def unmeasured(reason):
    return {"sources": [_source(k, "unmeasured", reason) for k in KINDS], "items": [], "totals": {}}


def _aged(mtime, now):
    """(estado pela idade, idade, motivo) de um arquivo ou fetch; a hora do futuro não é dado fresco."""
    age = int(now - mtime)
    if age < -pulse.CLOCK_SKEW_S:
        return "degraded", None, "relógio adiantado"
    return ("stale" if age > pulse.DEFAULT_STALE_AFTER else "measured"), max(0, age), ""


def _iso_z(value):
    """A hora do provider em segundos e Z, ou None se falta, é só uma data ou não se lê."""
    try:
        when = _dt.datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        return when.astimezone(_dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ") if when.tzinfo else None
    except (ValueError, OverflowError):
        return None


def _epoch(value):
    """A hora ISO com fuso em segundos, ou None."""
    try:
        when = _dt.datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        return when.timestamp() if when.tzinfo else None
    except (ValueError, OverflowError):
        return None


def _read(path):
    """(stat, bytes) de um arquivo comum dentro do teto. OSError se falta, não se lê, não é arquivo ou é grande demais."""
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_size > FILE_MAX:
            raise OSError("not a regular file, or too large")
        with os.fdopen(fd, "rb", closefd=False) as fh:
            return st, fh.read(FILE_MAX)
    finally:
        os.close(fd)


VIA = threading.local()   # .run: o scene_live.Runner desta linha de execução; o close() dele derruba o que ela tiver subido


def _run(cmd, cwd, timeout):
    """O stdout em texto, ou None se falhou. No tempo esgotado cai o grupo de processos inteiro."""
    if getattr(VIA, "run", None):
        rc, text = VIA.run(cmd, cwd, timeout)
        return text if rc == 0 else None
    env = {k: v for k, v in os.environ.items() if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")}   # venceriam o -C
    try:
        with subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                              env=env, start_new_session=True) as proc:
            try:
                raw = proc.communicate(timeout=timeout)[0]
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                return None
        return raw.decode("utf-8", "replace") if proc.returncode == 0 else None
    except OSError:
        return None


def main_checkout(path):
    """O checkout principal do repo, também a partir de uma worktree dele; o próprio caminho se o git não responde."""
    common = (_run(["git", "-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"], None, 5) or "").strip()
    return os.path.realpath(os.path.dirname(common) if common else path)


def slug_of(path):
    """O dono/repo do remote origin no GitHub, ou None. Credencial na URL do remote nunca sai daqui."""
    m = REMOTE.fullmatch((_run(["git", "-C", path, "config", "--get", "remote.origin.url"], None, 5) or "").strip())
    return m.group(1) if m else None


def pr_url(slug, number):
    return f"https://github.com/{slug}/pull/{number}"


# ── o checkout do core: dele saem o nome dos caches, o armazém local e o registro de posse ──
class Core:
    """O repo cujo pulso gravou os caches. Sem `path`, o repo onde este arquivo mora; fora de um git, tudo None."""

    def __init__(self, path=None):
        out = _run(["git", "-C", path or HERE, "rev-parse", "--path-format=absolute", "--git-common-dir"], None, 5)
        self.common = (out or "").strip() or None
        self.checkout = os.path.realpath(os.path.dirname(self.common)) if self.common else None
        self.repo = os.path.basename(self.checkout) if self.checkout else None
        self.slug = slug_of(self.checkout) if self.checkout else None
        self.stores = Stores(self)

    def cache(self, name):
        """O caminho que o baton-pulse.sh dá ao cache: <estado>/<name>-<12 do sha256 do git common dir>.json."""
        digest = hashlib.sha256(self.common.encode("utf-8", "surrogateescape")).hexdigest()[:12]
        return os.path.join(os.path.dirname(pulse.default_tsv()), f"{name}-{digest}.json")

    def is_source(self):
        """Sem carimbo .onion-version, é a fonte (a convenção do pulso)."""
        return self.role()[0]

    def role(self):
        """(é a fonte?, o carimbo se leu ou não existe?)."""
        try:
            text = _read(os.path.join(self.checkout, ".claude", ".onion-version"))[1].decode("utf-8")
            role = re.search(r'^\s*role:\s*"?([a-z-]+)', text, re.M)
            return bool(role) and role.group(1) == "source", bool(role)
        except FileNotFoundError:
            return True, True
        except (OSError, UnicodeDecodeError, TypeError):   # TypeError: sem checkout
            return True, False


class Stores:
    """Os armazéns de card local desta máquina: o do core (`core_part`) e as pastas irmãs dele, as que houver, um por repo. Quem lê é o
    `local.pending`, com TM_LOCAL_ROOT nos outros. O armazém em que nenhum arquivo mudou não é relido, e a leitura guardada vale para a
    hora da conferência: o do core custa cerca de 4 s de CPU, e com a máquina cheia passava do prazo."""

    def __init__(self, core):
        self.core, self.memo, self.locks = core, {}, {}

    def own(self):
        """A pasta do core."""
        return os.environ.get("TM_LOCAL_ROOT", "").strip() or os.path.join(self.base(), self.name_of(self.core.checkout))

    @staticmethod
    def name_of(home):
        """O nome da pasta do armazém do checkout principal `home`, pela regra do root_dir() do quota-fallback.py (a bancada compara as duas).
        O hash é o do caminho: dois clones do mesmo repo têm armazéns diferentes."""
        name = re.sub(r"[^A-Za-z0-9._-]", "_", os.path.basename(home)) or "repo"
        return f"{name}-{hashlib.sha256(os.path.realpath(os.path.join(home, '.git')).encode()).hexdigest()[:8]}"

    @staticmethod
    def base():
        return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "onion", "tm-local")

    @staticmethod
    def _mark(path):
        """O que muda quando um card ou a entrega dele muda (a trava e a hora das pastas mudam com qualquer leitura alheia, e não contam). OSError se uma pasta existe e não se lê."""
        seen = []
        for part in ("", "store", os.path.join("store", "cards"), "delivery"):
            try:
                with os.scandir(os.path.join(path, part)) as rows:
                    seen += [(part, e.name, st.st_ino, st.st_ctime_ns, st.st_size) for e in rows if not e.name.endswith(".lock") and e.name not in ("store", "cards", "delivery") for st in [e.stat(follow_symlinks=False)]]
            except FileNotFoundError:
                if not part:
                    raise
        return sorted(seen)

    def core_part(self, today, run):
        """A leitura do armazém do core, ou None se ele não se leu. A pasta que não existe ou não se confere é lida sempre: quem diz o que falta é o `local.pending`."""
        return self._part(None, self.own(), today, run, pending_cmd())

    def _part(self, name, path, today, run, cmd):
        with self.locks.setdefault(name, threading.Lock()):   # uma leitura por armazém: a outra linha de execução espera esta, e a reaproveita
            try:
                key = today, self._mark(path)   # antes de ler: o que muda no meio pede outra leitura
            except OSError:
                if name is not None:
                    return None
                key = None
            if key is None or self.memo.get(name, (None,))[0] != key:
                raw = run(cmd)
                part = parse_cards(raw, today) if raw is not None else None
                if part is None or key is None:   # a que falhou não se guarda: a conferência seguinte tenta de novo
                    return part
                self.memo[name] = key, part
            return self.memo[name][1]

    def __call__(self, today, run):
        """{pasta: leitura, ou None se aquele armazém não se leu}; None se nem a lista deles se lê. `run` é (comando) -> texto ou None."""
        try:
            # a pasta de verdade antes do link que aponta para ela; o is_symlink vem primeiro: o is_dir levanta no link que aponta para si mesmo
            names = [n for _, n in sorted((e.is_symlink(), e.name) for e in os.scandir(self.base()) if STORE.fullmatch(e.name) and (e.is_symlink() or e.is_dir()))]
        except FileNotFoundError:
            return {}
        except OSError:
            return None
        seen, found = {os.path.realpath(self.own())}, {}
        for name in names:
            path = os.path.join(self.base(), name)
            if (real := os.path.realpath(path)) in seen:   # o do core, ou outro nome de um já lido
                continue
            seen.add(real)
            found[name] = self._part(name, path, today, run, ["env", f"TM_LOCAL_ROOT={path}", *pending_cmd()])
        return found


def pending_cmd():
    return [sys.executable, "-I", "-B", QUOTA_FALLBACK, "none", "py", "/dev/null", "local.pending"]


# ── cards ──
def _tz():
    try:
        import zoneinfo
        tz = zoneinfo.ZoneInfo(os.environ.get("BATON_TZ") or "America/Sao_Paulo")
    except Exception:  # noqa: BLE001  (sem base de fusos, o pulso também cai em UTC)
        tz = _dt.timezone.utc
    return tz


def _future(due, today):
    m = re.match(r"\d{4}-\d{2}-\d{2}", str(due or ""))
    try:
        return bool(m) and _dt.date.fromisoformat(m.group(0)).isoformat() > today
    except ValueError:
        return False


def parse_cards(raw, today):
    """{"cards", "bad", "truncated", "unreadable"} de uma resposta do task manager, ou None se a forma é outra."""
    try:
        data = json.loads(raw)
    except calls.BAD_JSON:
        return None
    if not isinstance(data, dict) or not isinstance(data.get("issues"), list):
        return None
    cards, bad = [], 0
    for it in data["issues"]:
        state = it.get("state") if isinstance(it, dict) else None
        kind = state.get("type") if isinstance(state, dict) else None
        ref = (it.get("identifier") or it.get("id")) if isinstance(it, dict) else None
        if not isinstance(kind, str) or not isinstance(ref, str) or not isinstance(it.get("title"), str):
            bad += 1
            continue
        kind, title, owner = kind.lower(), it["title"], BL_PREFIX.match(it["title"])
        if kind != "started" and kind not in BL_READY_TYPES + CLOSED_TYPES:   # estado desconhecido não vira item
            bad += 1
            continue
        waits = WAIT_TITLE.search(title) or (_future(it.get("dueDate"), today) and WAIT_DECL.search(str(it.get("description") or "")))
        lane = "in_progress" if kind == "started" else "ready" if kind in BL_READY_TYPES and not waits else None
        prio = it.get("priority")
        cards.append({"ref": ref, "uuids": {u for u in (it.get("id"), it.get("delivery_uuid")) if isinstance(u, str)}, "sent": it.get("delivery_uuid") if isinstance(it.get("delivery_uuid"), str) else None, "title": title, "closed": kind in CLOSED_TYPES,
                      "owners": {o.strip().lower() for o in re.split(r"[/,]", owner.group(1)) if o.strip()} if owner else set(),
                      "url": it.get("url"), "priority": prio if type(prio) is int and 0 <= prio <= 4 else None,
                      "lane": lane, "prio": prio if isinstance(prio, int) and 1 <= prio <= 4 else 5,   # 0 é «sem prioridade»
                      "since": _iso_z(it.get("startedAt")) if kind == "started" else None, "born": _iso_z(it.get("createdAt")) or "~"})
    return {"cards": cards, "bad": bad, "truncated": bool(data.get("truncated")), "unreadable": len(data.get("unreadable") or [])}


class Files:
    """Os caches de card, relidos só quando o arquivo ou o dia muda: o do backlog tem centenas de KB."""

    def __init__(self):
        self.lock, self.memo = threading.Lock(), {}

    def __call__(self, path, today):
        """(mtime, cards) ou (None, None) sem arquivo ou com outra forma."""
        try:
            st = os.stat(path)
            key = (st.st_ino, st.st_mtime_ns, st.st_size, today)
            with self.lock:
                if self.memo.get(path, (None,))[0] != key:
                    st, raw = _read(path)
                    self.memo[path] = ((st.st_ino, st.st_mtime_ns, st.st_size, today), st.st_mtime, parse_cards(raw, today))
                _, mtime, value = self.memo[path]
        except OSError:
            return None, None
        return (mtime, value) if value else (None, None)


def _gaps(part):
    return [text for n, text in ((part["bad"], f"{part['bad']} card(s) fora da forma"), (part["truncated"], "a lista bateu no teto"),
                                 (part["unreadable"], f"{part['unreadable']} card(s) ilegível(is) no armazém")) if n]


def provider_parts(core, files, today, live=None):
    """[(faixa, título, hora, leitura)] das duas listas do provider, cada uma do cache do pulso ou da leitura do scene_live.py, a mais nova; a leitura é None se faltou."""
    parts = []
    for name, lane, title in (("wip-cache", "in_progress", "em andamento"), ("backlog-cache", "ready", "prontos")) if core.common else ():
        mtime, part = files(core.cache(name), today)
        if live and (mtime is None or mtime - CARD_SLACK <= live["at"]):   # a leitura do próprio servidor é a mais nova
            mtime, part = live["at"], live[name]
        parts.append((lane, title, mtime, part))
    return parts


def provider_cards(core, parts, now):
    """(fonte, cards das duas faixas, faixas medidas por inteiro, tudo que o provider tem)."""
    if not core.common:
        return _source("card", "unmeasured", "não sei de que repo é o cache: suba com --repo"), [], set(), []
    every, whole, cards, worst, reasons, stamps = [], set(), [], [], [], []
    for lane, title, mtime, part in parts:
        if part is None:
            reasons.append(f"os {title} não foram medidos")
            worst.append("degraded")
            continue
        state, _, why = _aged(mtime, now)
        gaps = _gaps(part) + ([why] if why else [])
        worst += [state] + (["degraded"] if gaps else [])
        reasons += [f"{title}: {g}" for g in gaps]
        stamps.append(mtime)
        every += part["cards"]
        cards += [c for c in part["cards"] if c["lane"] == lane]
        if not _gaps(part):
            whole.add(lane)
    if not stamps:
        return _source("card", "unmeasured", "o pulso ainda não gravou os caches de card, ou a forma deles é outra"), [], set(), []
    status = next(s for s in ("stale", "degraded", "measured") if s in worst)
    if status == "stale":
        reasons.append("o cache está velho")
    return _source("card", status, "; ".join(reasons), pulse._iso(min(stamps)), _aged(min(stamps), now)[1]), cards, whole, every


def _updated(path, common, slug):
    """Quando se soube, pela última vez, onde o main do origin estava; None se nada prova.

    Prova é a linha do main num FETCH_HEAD (o git regrava o arquivo também no fetch que falha e no de outra branch) ou a
    última entrada do reflog de origin/main (fetch ou push que o moveu). O sha da linha tem de estar em origin/main: o fetch
    por URL traz o main sem mover origin/main.
    """
    root, stamps, heads = glob.escape(common), [], []
    for name in [os.path.join(common, "FETCH_HEAD"), *glob.glob(os.path.join(root, "worktrees", "*", "FETCH_HEAD"))]:
        try:
            st, raw = _read(name)
        except OSError:
            continue
        for ln in raw.decode("utf-8", "replace").splitlines():
            if "\tbranch 'main' of " in ln and (slug is None or re.search(re.escape(slug) + r"(?:\.git)?/?$", ln)):
                heads.append((st.st_mtime, ln.split("\t", 1)[0]))
                break
    for mtime, sha in sorted(heads, reverse=True):   # do mais novo ao mais velho: basta o primeiro que prova
        if re.fullmatch(r"[0-9a-f]{40,64}", sha) and _run(["git", "-C", path, "merge-base", "--is-ancestor", sha, "refs/remotes/origin/main"], None, 5) is not None:
            stamps.append(mtime)
            break
    try:
        last = _read(os.path.join(common, "logs", "refs", "remotes", "origin", "main"))[1].decode("utf-8", "replace").splitlines()[-1:]
        stamps += [float(m.group(1)) for ln in last for m in [re.search(r"> ([0-9]{9,11}) [+-][0-9]{4}(?:\t|$)", ln)] if m]
    except OSError:
        pass
    return max(stamps, default=None)


# ── o que custa caro e roda em segundo plano: posse, armazém local e git log ──
def read_registry(core):
    """({nome da pasta: caminho}, [(nomes do repo, sessão dona)]) do registro de posse, ou (None, None)."""
    out = _run(["bash", OWNERSHIP, "list", "--members", os.path.join(core.checkout, "docs/evolution/federation/members.yaml")], None, 10)
    if out is None:
        return None, None
    rows = [r for r in (ln.split("\t") for ln in out.splitlines()) if len(r) >= 4]
    folder = lambda r: os.path.basename(r[2].rstrip("/"))
    return {folder(r): r[2] for r in rows if r[2].startswith("/")}, [({r[0].lower(), folder(r).lower()} - {""}, r[1]) for r in rows]


def members_whole(core):
    """O members.yaml se lê e tem membros, e a lista privada, se existe, é das que o ownership.sh aceita? Ele responde rc 0 sem elas."""
    private = os.environ.get("ONION_PRIVATE_OWNERS_FILE") or os.path.expanduser("~/.config/onion/private-owner-sessions.tsv")
    try:
        if os.path.exists(private) and (not os.path.isfile(private) or not os.access(private, os.R_OK) or os.stat(private).st_mode & 0o077):
            return False
        data = scene_lint.load_yaml(os.path.join(core.checkout, "docs/evolution/federation/members.yaml"))
        return isinstance(data, dict) and isinstance(data.get("members"), list) and bool(data["members"])
    except Exception:  # noqa: BLE001  (o erro do YAML é de outro módulo; aqui só interessa que não se leu)
        return False


def loose_homes(core, homes):
    """Os checkouts do members.yaml com ciclo gravado que não estão em `homes`: membro sem sessão dona não sai no registro de posse.
    O ciclo deles não se lê aqui; quem usa a lista diz que falta. None se o members.yaml não se lê."""
    try:
        data = scene_lint.load_yaml(os.path.join(core.checkout, "docs/evolution/federation/members.yaml"))
        paths = {str(m.get("local_path") or "") for m in data["members"] if isinstance(m, dict)}
    except Exception:  # noqa: BLE001  (como no members_whole)
        return None
    found, known, mine = set(), {os.path.realpath(home) for home in homes}, os.path.expanduser("~")
    paths = {re.sub(r"^/(?:home|Users)/[^/]+(?=/)", lambda _: mine, p) for p in paths}   # a pasta do usuário desta máquina, como no ownership.sh
    for path in sorted(p for p in paths if p.startswith("/")):
        home = main_checkout(path)
        try:
            if os.path.realpath(home) not in known and any(n.endswith(".json") for n in os.listdir(os.path.join(home, ".claude", "sessions", "_cycle"))):
                found.add(home)
        except FileNotFoundError:
            continue
        except OSError:   # a pasta existe e não se lê: não se sabe se há ciclo
            found.add(home)
    return sorted(found)


def owned_repos(owners, seats):
    """{posto: [nomes de cada repo dele]}: os repos sem posto cuja sessão dona registrada tem um. Dona ambígua não vale."""
    own, by_name = {}, {name.lower(): name for name in seats}
    for names, session in owners or []:
        sessions = {s for other, s in owners if other & names}
        if session.lower() in by_name and len(sessions) == 1 and not names & set(by_name):
            own.setdefault(by_name[session.lower()], []).append(names)
    return own


def read_log(path, now):
    """Os PRs mergeados nas últimas 24 h em origin/main, e o que não se soube ler; None se não há git ou origin/main."""
    out = _run(["git", "-C", path, "log", "-z", "--first-parent", f"--since=@{int(now) - DAY_S}", f"--max-count={LOG_MAX}",
                "--format=tformat:%ct%x00%h%x00%p%x00%s%x00%b", "refs/remotes/origin/main", "--"], None, 5)
    common = _run(["git", "-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"], None, 5)
    if out is None or not common:
        return None
    cells = out.split("\0")   # mensagem de commit não leva NUL: nenhum texto de fora abre registro novo
    records = [cells[i:i + 5] for i in range(0, len(cells) - 4, 5)]
    merges, plain, slug, seen, loose = [], 0, slug_of(path), set(), None
    for when, sha, parents, subject, body in records:
        merge, squash = MERGE_PR.match(subject), SQUASH_PR.fullmatch(subject)
        if merge:
            number, title = merge.group(1), next((ln for ln in body.splitlines() if ln.strip()), subject)
        elif squash:
            number, title = squash.group(2), squash.group(1)
        elif len(parents.split()) > 1:   # merge feito à mão, sem PR
            number, title, loose = None, subject, max(loose or 0, int(when))
        else:
            plain, loose = plain + 1, max(loose or 0, int(when))   # `loose` é a hora do mais novo sem número de PR
            continue
        ref = pr_url(slug, number) if slug and number else sha
        if (number or sha) not in seen:   # dois commits com o número do mesmo PR são um merge; o log traz o mais novo antes
            seen.add(number or sha)
            merges.append({"ref": ref, "at": int(when), "title": title, "number": number and int(number), "branch": merge.group(2) if merge else ""})
    return {"merges": merges, "plain": plain, "loose": loose, "full": len(records) >= LOG_MAX, "fetched": _updated(path, common.strip(), slug), "slug": slug}


def _safe_log(path, now):
    """Um repo torto não derruba a leitura dos outros."""
    try:
        return read_log(path, now)
    except (ValueError, OverflowError):
        return None


def read_slow(core, now=None):
    """O que não cabe num pedido: {"at", "paths", "homes", "loose", "owners", "local", "logs"}. Cada parte que falha sai None."""
    now = now if now is not None else time.time()
    if not core.common:
        return {"at": now, "paths": None, "local": None, "logs": {}}
    whole = members_whole(core)   # antes de ler: o arquivo que se estraga no meio não passa por inteiro
    paths, owners = read_registry(core)
    known = {**(paths or {}), core.repo: core.checkout}
    today = _dt.datetime.fromtimestamp(now, _tz()).strftime("%Y-%m-%d")
    homes = {repo: main_checkout(path) for repo, path in known.items()}
    return {"at": now, "paths": paths, "homes": homes, "loose": loose_homes(core, homes.values()), "members_whole": whole, "owners": owners, "local": core.stores.core_part(today, lambda cmd: _run(cmd, core.checkout, CORE_STORE_S)),
            "logs": {repo: _safe_log(path, now) for repo, path in known.items()}}


def read_others(core, now=None):
    """{"at", "stores"} dos armazéns dos outros repos. Fora do read_slow: só a lista única os usa, e o /api/state não paga nem espera por eles."""
    now = now if now is not None else time.time()
    today = _dt.datetime.fromtimestamp(now, _tz()).strftime("%Y-%m-%d")
    return {"at": now, "stores": core.stores(today, lambda cmd: _run(cmd, core.checkout, 20)) if core.common else None}


def launch(target, *args):
    """A linha de execução já de pé, ou None se o sistema não deixou subir mais uma (o start() levanta RuntimeError): quem pede não cai por isso."""
    thread = threading.Thread(target=target, args=args, daemon=True)
    try:
        thread.start()
    except RuntimeError:
        return None
    return thread


class SlowCache:
    """A leitura cara do servidor: em segundo plano, uma por vez, e o pedido nunca espera por ela.

    Devolve (a última, ""); sem nenhuma, com a última falha ou acima de SLOW_KEEP, devolve (None, o motivo).
    Só lê quando alguém pergunta: sem página aberta, não gasta nada.
    """

    def __init__(self, reader, clock=time.monotonic):
        self.reader, self.clock, self.lock, self.last, self.busy = reader, clock, threading.Lock(), None, False

    def _read(self, started):
        value = None
        try:
            value = self.reader()
        finally:
            with self.lock:
                self.last, self.busy = (started, value), False

    def __call__(self):
        with self.lock:
            now = self.clock()
            if not self.busy and (self.last is None or now - self.last[0] >= SLOW_TTL):
                self.busy = launch(self._read, now) is not None   # com a trava: o _read só a solta depois
            if self.last is None:
                return None, PENDING
            if now - self.last[0] >= SLOW_KEEP:
                return None, EXPIRED
            return self.last[1], "" if self.last[1] else FAILED


class Soon:
    """As sessões vivas para a lista única: relidas em segundo plano, porque julgar uma lista nova sobe um processo.

    Responde com a última leitura. Sem nenhuma, ou acima de SLOW_TTL, espera a nova até SOON_WAIT; não veio, é «não li».
    """

    def __init__(self, read, clock=time.monotonic):
        self.read, self.clock, self.lock, self.last, self.run = read, clock, threading.Lock(), None, None

    def _read(self, started, done):
        value = {}, False
        try:
            value = self.read(time.time())
        finally:
            with self.lock:
                self.last, self.run = (started, value), None
            done.set()

    def __call__(self, now=None):
        with self.lock:
            if self.run is None and (self.last is None or self.clock() - self.last[0] >= SOON_S):
                self.run = threading.Event()
                if not launch(self._read, self.clock(), self.run):
                    self.run = None
            run, old = self.run, self.last is None or self.clock() - self.last[0] >= SLOW_TTL
        if run and old:
            run.wait(SOON_WAIT)
        with self.lock:
            return self.last[1] if self.last and self.clock() - self.last[0] < SLOW_TTL else ({}, False)


# ── a etapa do ciclo de cada card (SAC-1704) ──
def cycle_path(state, card):
    """O nome da régua do ciclo gravado, ou None se a forma não é a que se conhece."""
    if not isinstance(state, dict) or state.get("card") != card or "schema" in state or state.get("path") not in ("full", "trivial") \
            or state.get("receipt_policy") not in (None, "required"):
        return None
    done = state.get("stages")
    if not isinstance(done, dict) or not set(done) <= set(CYCLE_PATHS["full"]):
        return None
    return "light" if state["path"] == "trivial" else "full" if state.get("receipt_policy") else "legacy"


def cycle_stage(state, card):
    """(a etapa devida, o ciclo fechou?): a primeira da régua que ainda não foi aceita, ou (`done`, True) com todas aceitas. None se a forma não é a que se conhece.

    É a única dona desta conta: quem mostrar a etapa de um card noutro lugar chama esta função.
    """
    path = cycle_path(state, card)
    if path is None:
        return None
    due = next((s for s in CYCLE_PATHS[path] if s not in state["stages"]), None)
    return due or "done", due is None   # `done` devido é o merge que falta; fechado, não falta nada


def cycle_moves(state, card):
    """[(etapa de onde saiu, etapa a que chegou ou None se o ciclo fechou, hora em segundos)], ou None se a forma ou uma hora não se lê.

    A hora é a do aceite da etapa. O motor só guarda o último aceite de cada uma: o que um `rewind` desfez não está aqui.
    """
    path = cycle_path(state, card)
    if path is None or not set(state["stages"]) <= set(CYCLE_PATHS[path]):
        return None
    moves = []
    for stage, to in zip(CYCLE_PATHS[path], (*CYCLE_PATHS[path][1:], None)):
        if stage in state["stages"]:
            kept = state["stages"][stage]
            at = _epoch(kept.get("done_at")) if isinstance(kept, dict) else None
            if at is None:
                return None
            moves.append((stage, to, at))
    return moves


class CycleHomes:
    """De que pasta sai o ciclo de um card: este é o único lugar que o diz. Cada checkout que o registro de posse conhece, e o do core,
    é uma casa; a worktree conta como o checkout principal dela (`read_slow`). Casa sem a pasta `_cycle` é casa sem ciclo."""

    def __init__(self, core, slow, spots, whole):
        self.core, self.homes, self.spots, self.read, self.cards = core, dict(slow.get("homes") or {}), spots, 0, {}   # cards: {id: [casas]}
        if core.checkout:
            self.homes[core.repo] = core.checkout
        self.blind = 0 if whole else 1   # sem o registro inteiro, pode haver casa que não se viu
        self.lost = slow.get("paths") is None   # o registro de posse não se leu: não dá para dizer quem está fora dele
        self.loose = slow.get("loose")   # as que têm ciclo e estão fora do registro de posse: não se leem, mas se diz que faltam
        self.taken = set()   # {(casa, KG-<n>)}: o número já é de um card do armazém daquela casa
        self.shut = set()   # as casas cuja pasta de ciclos existe e não se lê
        for home in set(self.homes.values()):
            try:
                names = os.listdir(self.folder(home))
            except FileNotFoundError:
                names = ()
            except OSError:
                self.blind += 1
                self.shut.add(home)
                continue
            self.read += 1
            for name in names:
                if name.endswith(".json"):
                    self.cards.setdefault(name[:-5], []).append(home)

    def folder(self, home):
        return home == self.core.checkout and os.environ.get("CYCLE_STATE_DIR") or os.path.join(home, ".claude", "sessions", "_cycle")

    def of(self, refs, station):
        """(pasta, id, False) do ciclo do card; (None, None, False) sem ciclo. `refs` é o id do card e, depois, os locais dele.

        O id próprio vale em qualquer casa e vem primeiro. O local só responde quando ele não tem ciclo, e só na casa do core, que
        é quem o numera: noutra casa o mesmo KG-<n> é outro card.

        Em duas casas ou mais vale a do posto; se ele não aponta uma só, (None, None, True): não se adivinha.
        O mesmo vale para o KG-<n> cuja única casa, fora a do core, contradiz o posto.
        O id sai da listagem da pasta: texto de fora nunca vira caminho.
        """
        found = {home: refs[0] for home in self.cards.get(refs[0], ()) if (home, refs[0]) not in self.taken}
        if not found:
            found = {home: ref for ref in reversed(refs[1:]) for home in self.cards.get(ref, ()) if home == self.core.checkout}
        # cada armazém numera o KG-<n> por si, e o da lista é o do core: noutra casa, que não a do posto, pode ser outro card
        alien = station and any(ref.startswith("KG-") and home != self.core.checkout for home, ref in found.items())
        if len(found) > 1 or alien:
            mine = {self.homes.get(repo) for repo, stations in self.spots.items() if station in stations} & set(found)
            if len(mine) != 1:
                return None, None, True
            found = {home: found[home] for home in mine}
        return next(((self.folder(home), ref, False) for home, ref in found.items()), (None, None, False))

    def at(self, repo, ref):
        """O mesmo para o card do armazém de outro repo: só a casa dele o numera."""
        home = self.homes.get(repo)
        return (self.folder(home), ref, False) if home in self.cards.get(ref, ()) else (None, None, False)


class Cycles:
    """Os estados que o engineer-cycle.sh grava, um arquivo por card, relidos só quando o arquivo muda."""

    def __init__(self):
        self.lock, self.memo = threading.Lock(), {}

    def stage(self, folder, card):
        """O que o cycle_stage diz do card, ou None se o arquivo não se lê. A pasta e o id são os que o CycleHomes.of deu."""
        return self._both(folder, card)[0]

    def moves(self, folder, card):
        """O que o cycle_moves diz do card, ou None."""
        return self._both(folder, card)[1]

    def _both(self, folder, card):
        path = os.path.join(folder, card + ".json")
        try:
            st = os.stat(path)
            key = (st.st_ino, st.st_mtime_ns, st.st_size)
            with self.lock:
                had = self.memo.get(path)
                if not (had and had[0] == key):   # a chave inteira: o motor troca o arquivo, e o tamanho pode ser o mesmo
                    state = json.loads(_read(path)[1])
                    had = self.memo[path] = key, (cycle_stage(state, card), cycle_moves(state, card))
                return had[1]
        except (OSError, *calls.BAD_JSON):
            return None, None


class Reader:
    """O que o servidor guarda entre pedidos. `live` são os avisos (scene_live.Live), que só o servidor do operador liga."""

    def __init__(self, repo=None):
        self.core, self.files, self.live = Core(repo), Files(), None
        self.slow, self.others, self.cycles = SlowCache(lambda: self._killable(read_slow)), SlowCache(lambda: self._killable(read_others)), Cycles()
        self.good, self.soon, self.provider = {}, Soon(self.alive), None   # da lista única: a última leitura boa de cada parte, e o nome do provider
        self.heard, self.unnamed = None, False   # a hora da última leitura inteira das sessões vivas; ela trouxe linha sem id?
        self.sessions, self.judged = None, {}   # o scene_calls.LiveStates do servidor; {pasta de config: (hora da lista, vivas)}

    def _killable(self, read):
        """A leitura em segundo plano, com os processos dela no Runner do servidor: encerrar não deixa filho para trás."""
        VIA.run = self.live.run if self.live else None
        return read(self.core)

    def keep(self, name, at, value):
        """(hora, leitura, falhou?): a leitura de agora, ou a última boa se ela faltou."""
        if value is not None:
            self.good[name] = at, value
            return at, value, False
        return (*self.good.get(name, (None, None)), True)

    def alive(self, now):
        """({id: pasta} das sessões vivas desta máquina, todas as listas foram lidas?)."""
        try:
            lists = self.sessions._caches(now) if self.sessions else \
                [(d, lambda at, d=d: calls.live_sessions(at, d)) for d in (None, *calls.config_dirs())]
        except (OSError, ValueError):
            return {}, False
        found, whole, hours, unnamed = {}, True, [], False
        for path, read in lists:
            got = read(now) if calls.folder_readable(path) else None
            if got and self.judged.get(path, (None,))[0] != got[0]:   # a mesma lista não se julga duas vezes
                self.judged[path] = got[0], judge(got[1])
            live = self.judged[path][1] if got else None
            whole = whole and live is not None
            found.update(live or {})
            hours += [got[0]] if live is not None else []
            unnamed = unnamed or bool(got) and not all(map(calls.session_id, got[1]))
        self.unnamed = unnamed
        if whole and hours:
            self.heard = min(hours)
        return found, whole


# ── o card que cada sessão declarou (SAC-1692) ──
def judge(rows):
    """{id: pasta} das sessões vivas de uma lista do harness, pela regra única do session-liveness.sh; None se ela não respondeu."""
    try:
        r = subprocess.run(["bash", LIVENESS, "classify", "-"], input=json.dumps(rows), capture_output=True, text=True, timeout=10)
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    if r.returncode != 0:
        return None
    live = {c[0] for c in (ln.split("\t") for ln in r.stdout.splitlines()) if len(c) > 6 and c[6] == "live"}
    return {sid: row.get("cwd") for row in rows if (sid := calls.session_id(row)) in live}


def registry():
    """O módulo work_now.py, dono da forma e do lugar do registro; None se esta instalação não o tem."""
    if not hasattr(registry, "mod"):
        registry.mod = None
        if os.path.isfile(WORK_NOW):
            spec = importlib.util.spec_from_file_location("work_now", WORK_NOW)
            registry.mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(registry.mod)
    return registry.mod


def card_key(ref, repo):
    """O KG-<n> é numerado por repositório; a ref do provider vale em todos."""
    return ref, repo if ref.startswith("KG-") else None


def declarations(reader, here, now, reads=None):
    """({chave do card: {repo: {since, renewed, late}}}, {repo com sessão viva}, {repo sem leitura completa}) dos repos `here`.

    Com `here` None (a lista única), os de todas as sessões vivas; o repo None é o da sessão cuja pasta não se leu."""
    work, (alive, whole) = registry(), reader.alive(now)
    cards, manned, blind = {}, set(), set() if whole and work else set(here or ())
    limit = _dt.datetime.fromtimestamp(now - DAY_S, _dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for sid, cwd in alive.items():
        repo = calls.repo_of(cwd) if here is not None else calls.repo_read(cwd)
        if here is not None and repo not in here:
            continue
        manned.add(repo)
        try:
            mine = work.read(work.path_of(sid)) if work else None
        except (OSError, work.Fail):
            mine = None
        if mine is None:
            blind.add(repo)
        for c in mine or []:
            late, homes = c["renewed_at"] < limit, cards.setdefault(card_key(c["ref"], c["repo"]), {})
            old = homes.get(repo)
            if old is None or old["late"] and not late:      # a vencida não empresta o `since` à que está em dia
                homes[repo] = {"since": c["since"], "renewed": c["renewed_at"], "late": late}
            elif old["late"] == late:      # duas sessões do posto no mesmo card
                old.update(since=min(old["since"], c["since"]), renewed=max(old["renewed"], c["renewed_at"]))
    if reads:
        reads.told("sessions", whole and not reader.unnamed, reader.heard)
        reads.told("records", bool(work) and not blind, now)
        reads.told("folders", None not in manned, now)
    return cards, manned, blind


# ── postos ──
def away_of(repo, scene, result):
    """{(posto, id do ator)} do repo em outra máquina."""
    here, found = {f[2] for f in calls.places_of(repo, scene, result)}, set()
    for a in scene.get("actors") or []:
        b = a.get("binding") or {}
        if b.get("kind") == "session" and (b.get("match") or {}).get("repo") == repo and a.get("id") not in here:
            found.add((a.get("station"), a.get("id")))
    for a in (result or {}).get("actors") or []:   # o discover põe `--<máquina>` no posto de fora, e a máquina no título
        if a.get("discovered") and "--" in a["station"] and a["title"].startswith(f"Sessão {repo} · "):
            found.add((a["station"], a["id"]))
    return found


def seats_of(scene, result, reads=None, notes=None):
    """(postos, divididos, espelhos, de fora): {repo: (posto, ator, ids)} do posto único em que o repo conta, {repo: ids} dos
    que têm mais de um, {repo: ids} dos atores de outra máquina cujo repo conta num posto desta, e os repos que só têm posto lá."""
    repos = {((a.get("binding") or {}).get("match") or {}).get("repo") for a in scene.get("actors") or []}
    actors = (result or {}).get("actors") or []
    repos |= {a["title"][len("Sessão "):].partition(" · ")[0] for a in actors if a.get("discovered") and a["title"].startswith("Sessão ")}
    live = [a["id"] for a in actors if a.get("class") not in (None, "UNREACHABLE")]
    seats, split, mirrors, remote = {}, {}, {}, set()
    for repo in sorted(r for r in repos if isinstance(r, str) and r):
        station, ids = calls.seat_of(repo, scene, result, True)
        away = away_of(repo, scene, result)
        if station and ids:   # o mesmo ator que o calls acende: o primeiro do repo com sessão viva
            seats[repo] = (station, next((i for i in live if i in ids), sorted(ids)[0]), ids)
            if away:
                mirrors[repo] = sorted(i for _, i in away)
        elif (found := calls.places_of(repo, scene, result)) or len({s for s, _ in away}) > 1:
            split[repo] = sorted({f[2] for f in found} | {i for _, i in away})
        elif away:
            ids = sorted(i for _, i in away)
            seats[repo] = (next(iter(away))[0], next((i for i in live if i in ids), ids[0]), ids)
            remote.add(repo)
    if reads:
        shots = [(s["machine"], s["status"], "") for s in result["sources"].values()] if (result or {}).get("sources") else \
            [(None, (result or {}).get("status"), ((result or {}).get("discovered") or {}).get("frozen_reason"))]
        shots += notes or []   # o que o resolve anotou soma, não troca: ele pode ter lido bem e falhado depois
        at = pulse._iso_to_ts(result["at"]) if (result or {}).get("at") else None
        for name, far in (("snapshot", False), ("far-snapshot", True)):   # sem fonte desta máquina na cena, não há retrato daqui a ler
            reads.told(name, all(status in ("measured", "stale") and not frozen for machine, status, frozen in shots if (machine is not None) == far), at)
        reads.stale = any(status == "stale" for _, status, _ in shots)
    return seats, split, mirrors, remote


def spots_of(scene, result, seats, split):
    """{repo: [postos]}: o repo com dois postos conta nos dois."""
    return {**{repo: [seat[0]] for repo, seat in seats.items()},
            **{repo: sorted({f[0] for f in calls.places_of(repo, scene, result)} | {s for s, _ in away_of(repo, scene, result)}) for repo in split}}


def labels_of(scene, seats, core, paths, result, mirrors=None, guess=False, reads=None):
    """({rótulo: [repos]}, o owners.tsv foi lido?, [rótulos em conflito]), pela regra do pulso: a linha do owners.tsv vence os derivados.

    Os `owner_labels` do ator na cena se somam: o owners.tsv guarda um rótulo só por sessão. O que já é de outro posto por aquela
    regra não se soma: fica só com ele, e entra na lista de conflitos. Os do espelho do ator em outra máquina vêm por último, e
    cedem a qualquer posto que já tenha o rótulo, também pelo `owner_labels` dele. Com `guess`, a linha do owners.tsv por caminho vale
    pelo nome da pasta: é o que o registro de posse poderia ter dito, e serve só para saber que rótulos dependem dele.
    """
    declared, ok, torn = {}, True, False
    try:
        text = _read(os.path.join(os.path.dirname(pulse.default_tsv()), "owners.tsv"))[1].decode("utf-8")
        rows = [ln.split("\t") for ln in text.split("\n") if ln.strip() and not ln.startswith("#")]
        declared, torn = {r[0]: r[1] for r in rows if len(r) >= 2}, any(len(r) < 2 for r in rows)
    except FileNotFoundError:
        pass
    except (OSError, UnicodeDecodeError):
        ok = False
    sids = {a["id"]: (a.get("row") or {}).get("ref") for a in (result or {}).get("actors") or []}
    extra = {a.get("id"): a.get("owner_labels") or [] for a in scene.get("actors") or []}
    source, labels = bool(core.common) and core.is_source(), {}
    if guess:
        paths = {os.path.basename(k): k for k in declared if k.startswith("/")}
    for repo, (_, _, ids) in seats.items():
        own = next((declared[k] for k in [*(sids.get(i) for i in ids), repo, (paths or {}).get(repo)] if k and k in declared), None)
        names = {own} if own else {repo, repo.removeprefix("onion-")} | ({"core"} if source and repo == core.repo else set())
        for name in {n.lower() for n in names}:
            labels.setdefault(name, []).append(repo)
    ruled, clash = {name: list(repos) for name, repos in labels.items()}, set()
    for repo, (_, _, ids) in seats.items():
        for name in {n.lower() for i in ids for n in extra.get(i, [])}:
            if name not in ruled:
                labels.setdefault(name, []).append(repo)
            elif repo not in ruled[name]:
                clash.add(name)
    for repo, ids in sorted((mirrors or {}).items()):
        for name in sorted({n.lower() for i in ids for n in extra.get(i, [])}):
            if labels.setdefault(name, [repo]) != [repo] and repo not in labels[name]:
                clash.add(name)
    if reads:
        reads.told("labels", ok and not torn, time.time())
        reads.told("role", bool(core.common) and core.role()[1], time.time())
        reads.told("dispute", not clash, time.time())
    return labels, ok, sorted(clash)


def foreign_repos(census):
    """Os repos que o censo pede além do próprio, na mesma pasta dele; None se a lista não se lê."""
    try:
        text = _read(os.path.join(os.path.dirname(census), "foreign-repos.txt"))[1].decode("utf-8")
        return {ln.partition("#")[0].strip().lower() for ln in text.split("\n")} - {""}
    except (OSError, UnicodeDecodeError):
        return None


# ── os avisos: a leitura do GitHub que é mais nova que a do pulso ou a do git ──
def live_repos(live, slow, seats, owned):
    """({dono/nome: leitura}, {pasta: dono/nome}) dos repos que contam num posto. Diz à leitura em segundo plano quais são eles."""
    if live is None:
        return {}, {}
    mine = {repo.lower() for repo in seats} | {name for repos in owned.values() for names in repos for name in names}
    live.known.update({repo: log["slug"] for repo, log in slow["logs"].items() if log and log["slug"]})
    slugs = {slug for repo, slug in live.known.items() if repo.lower() in mine}
    live.want(slugs)
    return {slug: data for slug in sorted(slugs) if (data := live.repo(slug))}, live.known


def live_census(fresh, core, src, rows):
    """(linhas, {repo lido no GitHub: a lista está inteira}, hora da leitura mais velha): o censo com os repos relidos no lugar."""
    census = _dt.datetime.fromisoformat(src["at"]).timestamp() if src["at"] else 0
    fresh = {slug: data for slug, data in fresh.items() if data["at"] + LIVE_SLACK >= census}
    gone = {name.lower() for slug, data in fresh.items() for name in (slug, data["name"])}   # o nome do remoto e o de hoje
    slug_in = lambda ref: ((core.slug or "") if ref.startswith("PR#") else ref.rpartition("#")[0]).lower()
    rows, whole, told = [r for r in rows if slug_in(r["ref"]) not in gone], {}, set()
    for slug, data in sorted(fresh.items(), key=lambda x: x[0] != x[1]["name"]):   # o checkout com o nome de hoje vem antes
        if data["name"].lower() in told:   # dois checkouts do mesmo repo, um com o remoto velho: conta uma vez
            continue
        told.add(data["name"].lower())
        repo = core.repo if slug == core.slug else slug.rpartition("/")[2]
        whole[repo.lower()] = data["open_whole"]
        rows += [{"ref": f"{data['name']}#{n}", "repo": repo, "label": title} for n, title in sorted(data["open"].items())]
    return rows, whole, min((data["at"] for data in fresh.values()), default=None)


def live_log(log, data):
    """O `git log` do posto somado aos merges do GitHub: merge não se desfaz, e cada um conta uma vez. A hora é a da leitura mais nova."""
    if not data:
        return log
    if not log:   # não ler o git não é o git não ter nada: os itens ficam, o total não se sabe, e o posto não conta como lido
        return {"merges": data["merged"], "plain": 0, "full": True, "fetched": data["at"], "slug": data["name"], "live": True, "unread": True}
    urls, shas = {m["ref"].rpartition("/")[2] for m in data["merged"]}, [m["sha"] for m in data["merged"]]
    only_git = [m for m in log["merges"] if (m["ref"].rpartition("/")[2] not in urls if m["ref"].startswith("https://")
                                             else not any(sha.startswith(m["ref"]) for sha in shas))]   # a mensagem trocada só tem o sha
    log = dict(log, merges=data["merged"] + only_git, slug=data["name"])
    if (log["fetched"] or 0) > data["at"] + LIVE_SLACK:
        return log
    return dict(log, plain=0, full=not data["merged_whole"], fetched=data["at"], live=True)


# ── projeção ──
def homes_of(card, labels, seats):
    """{ator: repo} dos postos do dono que o título do card nomeia."""
    return {seats[r][1]: r for o in card["owners"] for r in labels.get(o, [])}


def provider_id(core):
    """O provider ativo, pelo env-check.sh (que só diz o nome); «provider» se ele não é um dos que listam cards."""
    out = (_run(["bash", ENV_CHECK, "--provider"], core.checkout, 5) or "").strip() if core.checkout else ""
    return out if out in CARD_HOSTS else "provider"


def card_url(value, provider):
    """A URL do card, só https, no endereço do provider ativo e sem aspas, «<», «>», espaço nem barra invertida; senão None."""
    try:
        parts = urllib.parse.urlsplit(value) if isinstance(value, str) and re.fullmatch(r"[!#-&(-;=?-\[\]-~]{1,%d}" % URL_MAX, value) else None
        return value if parts and parts.scheme == "https" and parts.netloc == CARD_HOSTS.get(provider) else None
    except ValueError:
        return None


def _quick(reader, now):
    """O leitor de um pedido: as sessões vivas não se julgam dentro dele; uma leitura só, para a lista e o status falarem da mesma."""
    alive = reader.soon(now)
    quick = copy.copy(reader)
    quick.alive = lambda _now: alive
    return quick


def card_list(scene, result, reader, now=None, notes=None):
    """A lista única dos cards abertos (SAC-1696), com ou sem posto e dono: {"rev", "as_of", "sources", "items", "total", "truncated"}.

    Os cards locais são os do armazém do core (fonte `kg`) e os de cada armazém irmão desta máquina (`kg:<repo>`, uma fonte cada). O card
    do irmão leva o repo no `ref` (`<repo>/KG-<n>`) e em `store`: cada armazém numera por si, e KG-1 há em mais de um.

    Usa as leituras que o bloco `work` já faz: aqui nada pergunta ao provider (quem relê é o scene_live.py, em segundo plano). A fonte que falhou segue com a última leitura boa e
    a hora dela, `degraded` (ou `stale`, se velha); sem nenhuma, `unmeasured`. O `total` é null se falta, falhou ou veio em parte
    alguma leitura: nunca um número menor calado. O `rev` não conta a hora de leitura nenhuma. A fonte `seats` diz se o posto se sabe
    (SeatReads). O card cujo posto a falha pode mudar sai com `station` null e `seat_unmeasured`. `notes` é o que o resolve anotou.
    """
    now = now if now is not None else time.time()
    try:
        out = project(scene, result, None, now, operator=True, reader=_quick(reader, now), listing=True, notes=notes)
    except Exception:  # noqa: BLE001  (como no work: a falha nunca passa por «zero cards»)
        out = {"as_of": None, "sources": [{"id": i, "status": "unmeasured", "as_of": None} for i in (reader.provider or "provider", "kg", "seats", "cycle")],
               "items": [], "total": None, "truncated": False}
    seen = [[(s["id"], s["status"]) for s in out["sources"]], out["items"], out["total"], out["truncated"], [(s.get("unreadable"), s.get("ambiguous")) for s in out["sources"]]]
    return {"rev": hashlib.sha256(json.dumps(seen, sort_keys=True).encode()).hexdigest()[:32], **out}


def list_age(as_of, now):
    return None if as_of is None else max(0, int(now - _dt.datetime.fromisoformat(as_of.replace("Z", "+00:00")).timestamp()))


# ── o histórico das etapas (SAC-1705) ──
def wip_limit():
    """A faixa de cards em andamento por dono, lida do baton-pulse.sh, o dono dos dois números, com as variáveis que ele aceita.

    `warn_from` é a contagem que já avisa; acima de `over_above`, estoura. O que não se lê, ou que o pulso recusaria, é null.
    """
    try:
        text = _read(BATON_PULSE)[1].decode("utf-8")
        warn, cap = (os.environ.get(f"BATON_WIP_{name}") or re.findall(rf'^WIP_{name}_DEFAULT="([^"\n]*)"$', text, re.M)[0] for name in ("WARN", "CAP"))
    except (OSError, UnicodeDecodeError, IndexError):
        warn = cap = ""
    good = all(re.fullmatch(r"[1-9][0-9]{0,3}", n, re.ASCII) for n in (warn, cap)) and int(cap) >= int(warn)
    return {"status": "measured" if good else "unmeasured", "warn_from": int(warn) + 1 if good else None, "over_above": int(cap) if good else None}


def stage_history(scene, result, reader, now=None, notes=None):
    """As mudanças de etapa dos últimos 14 dias: {"rev", "as_of", "days", "houses_known", "sources", "items", "wip"}, a mais nova antes.

    Uma fonte por casa, com o total dela. Casa sem ciclo gravado sai `unmeasured`, nunca zero; arquivo que não se lê, ou card que não se sabe
    de que casa é, é contado e deixa o total em null. O `rev` não conta a hora da leitura.
    """
    now = now if now is not None else time.time()
    try:
        out = project(scene, result, None, now, operator=True, reader=_quick(reader, now), listing="history", notes=notes)
    except Exception:  # noqa: BLE001  (como no card_list: a falha nunca passa por «nada mudou»)
        out = {"houses_known": False, "sources": [], "items": []}
    out = {"days": HISTORY_DAYS, **out, "wip": wip_limit()}
    return {"rev": hashlib.sha256(json.dumps(out, sort_keys=True).encode()).hexdigest()[:32], "as_of": pulse._iso(now).replace("+00:00", "Z"), **out}


def _touched(path):
    """Quando o motor gravou o arquivo; infinito se não se sabe (conta como lacuna)."""
    try:
        return os.stat(path).st_mtime
    except OSError:
        return float("inf")


def _history(places, listed, now):
    cycles, stations = places.cycles, {i["ref"]: i["station"] for i in listed["items"]}
    houses = {home: {"torn": 0, "doubt": 0, "total": 0} for home in set(cycles.homes.values())}
    moves, since = [], now - HISTORY_DAYS * DAY_S
    for ref, homes in cycles.cards.items():
        # o KG-<n> é de cada armazém: em duas casas são dois cards. O id do provider é um card só, e quem escolhe a casa é o CycleHomes.of
        mine = homes if ref.startswith("KG-") else [home for home in homes if cycles.folder(home) == cycles.of([ref], stations.get(ref))[0]]
        # a dúvida só pesa se alguma das cópias mudou na janela: a antiga não esconde o total de hoje
        if not mine and any(at >= since for home in homes for _, _, at in places.reader.cycles.moves(cycles.folder(home), ref) or [(None, None, _touched(os.path.join(cycles.folder(home), ref + ".json")))]):
            for home in homes:
                houses[home]["doubt"] += 1
        for home in mine:
            found = places.reader.cycles.moves(cycles.folder(home), ref)
            if found is None or any(at > now + pulse.CLOCK_SKEW_S for _, _, at in found):   # a hora do futuro não é uma mudança que houve
                houses[home]["torn"] += _touched(os.path.join(cycles.folder(home), ref + ".json")) >= since   # o velho não teve mudança na janela
                continue
            card = places.ran.get((cycles.folder(home), ref), ref)   # o ciclo corrido pelo id local é o do card que já subiu
            fresh = [(at, card, home, stage, to) for stage, to, at in found if at >= since]
            houses[home]["total"] += len(fresh)
            moves += fresh
    order = {stage: n for n, stage in enumerate(CYCLE_PATHS["full"])}
    moves.sort(key=lambda m: (m[0], order[m[3]], m[1], m[2]), reverse=True)
    name = lambda home: _clean(places.core.repo if home == places.core.checkout else os.path.basename(home), REF_MAX)
    kept, sources = {home for homes in cycles.cards.values() for home in homes}, []
    for home, h in sorted(houses.items(), key=lambda pair: (name(pair[0]), pair[0])):
        why = "a pasta de ciclos não pôde ser lida" if home in cycles.shut else "sem ciclo gravado" if home not in kept else ""
        why = why or "; ".join(text for n, text in ((h["torn"], "ciclo gravado que não se lê"), (h["doubt"], "card com ciclo em mais de uma casa")) if n)
        status = "unmeasured" if home not in kept else "degraded" if why else "measured"
        sources.append({"house": name(home), "status": status, "total": None if why else h["total"], "reason": why,
                        **({"unreadable": h["torn"]} if h["torn"] else {}), **({"ambiguous": h["doubt"]} if h["doubt"] else {})})
    sources += [{"house": name(home), "status": "unmeasured", "total": None, "reason": "o registro de posse não se leu" if cycles.lost else "tem ciclo, ou pasta de ciclos que não se lê, e está fora do registro de posse"}
                for home in sorted(cycles.loose or ())]
    return {"houses_known": not cycles.blind and cycles.loose == [], "sources": sources,
            "items": [{"card": _clean(card, REF_MAX), "house": name(home), "from": stage, "to": to,
                       "at": _dt.datetime.fromtimestamp(at, _dt.timezone.utc).strftime("%Y-%m-%dT%H:%MZ")} for at, card, home, stage, to in moves]}


# ── as entregas de hoje (SAC-1704) ──
def cited(prefixes, *texts):
    """O primeiro card que os textos citam, de um prefixo que as listas de cards conhecem (o UTF-8 não é um), ou None."""
    known = "|".join(sorted(map(re.escape, prefixes), key=len, reverse=True))
    for text in texts:
        if m := re.search(rf"(?<![A-Za-z0-9])({known})-([1-9][0-9]{{0,8}})(?![0-9])", text, re.I) if known else None:
            return f"{next(p for p in prefixes if p.lower() == m.group(1).lower())}-{m.group(2)}"
    return None


def deliveries(scene, result, reader, now=None, notes=None):
    """Os PRs mesclados hoje, dia de Brasília, nos repos dos postos: {"rev", "day", "utc_offset", "measured_at", "seats_known", "sources", "items", "total"}.

    Só o git desta máquina, pela leitura em segundo plano que o bloco `work` já faz: nem rede, nem GitHub, nem fetch. Uma fonte por
    posto. O que falta nela é dito em `reason` e deixa em null o total dela e o de fora: nunca um zero que não se mediu.
    """
    now = now if now is not None else time.time()
    try:
        out = _deliveries(scene, result, reader, now, notes)
    except Exception:  # noqa: BLE001  (como no card_list: a falha nunca passa por «nada foi entregue»)
        out = {"measured_at": None, "seats_known": False, "sources": [], "items": [], "total": None}
    out = {"day": _dt.datetime.fromtimestamp(now, BRASILIA).strftime("%Y-%m-%d"), "utc_offset": "-03:00", **out}
    seen = [out["day"], out["seats_known"], [(s["station"], s["status"], s["reason"], s["total"]) for s in out["sources"]], out["items"], out["total"]]
    return {"rev": hashlib.sha256(json.dumps(seen, sort_keys=True).encode()).hexdigest()[:32], **out}


def _deliveries(scene, result, reader, now, notes):
    slow, why = reader.slow()
    start = _dt.datetime.fromtimestamp(now, BRASILIA).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
    reads, stations, found = SeatReads(), {}, {}
    seats, split, _, _ = seats_of(scene, result, reads, notes)
    for repo, spots in spots_of(scene, result, seats, split).items():
        for station in spots:
            stations.setdefault(station, []).append(repo)
    today = _dt.datetime.fromtimestamp(now, _tz()).strftime("%Y-%m-%d")
    lists = [p[3] for p in provider_parts(reader.core, reader.files, today)] + [slow and slow["local"]]
    prefixes = {c["ref"].rpartition("-")[0] for part in lists if part for c in part["cards"]} - {""}
    sources = []
    for station, repos in sorted(stations.items()):
        gaps, stamps, stale, mine, read = [], [], False, set(), 0
        for repo in repos:
            log = slow["logs"].get(repo) if slow else None
            if not log:
                gaps.append(why or ("o origin/main do checkout não pôde ser lido" if repo in slow["logs"] else "nenhum checkout nesta máquina, no registro de posse"))
                continue
            read += 1
            state = _aged(log["fetched"], now)[0] if log["fetched"] is not None else "stale"
            stale = stale or state == "stale"
            stamps += [log["fetched"]] if log["fetched"] is not None else []
            gaps += ["origin/main sem atualização há pouco"] if state == "stale" else ["relógio adiantado"] if state == "degraded" else []
            gaps += ["sem leitura do origin/main no dia de hoje"] if log["fetched"] is not None and log["fetched"] < start else []   # o zero da madrugada
            gaps += ["commit sem número de PR"] if (log["loose"] or 0) >= start else []
            gaps += [f"mais de {LOG_MAX} commits em 24 h"] if log["full"] else []
            for m in log["merges"]:
                if m["number"] and start <= m["at"] < start + DAY_S:
                    key = m["ref"] if log["slug"] else (repo, m["number"])   # dois checkouts do mesmo remoto são o mesmo PR
                    found.setdefault(key, (m, log["slug"], set()))[2].add(station)
                    mine.add(key)
        sources.append({"station": station, "status": "unmeasured" if not read else "stale" if stale else "degraded" if gaps else "measured",
                        "as_of": pulse._iso(min(stamps)).replace("+00:00", "Z") if stamps else None, "age_s": _aged(min(stamps), now)[1] if stamps else None,
                        "total": None if gaps else len(mine), "reason": "; ".join(dict.fromkeys(gaps))})
    items = []
    for m, slug, spots in found.values():
        card = cited(prefixes, m["title"], m["branch"])
        items.append({"station": min(spots) if len(spots) == 1 else None, "number": m["number"], "title": _clean(m["title"], calls.LABEL_MAX),
                      "at": pulse._iso(m["at"]).replace("+00:00", "Z"), "url": m["ref"] if slug else None,
                      **({"stations": sorted(spots)} if len(spots) > 1 else {}), **({"card": card} if card else {})})
    items.sort(key=lambda i: (i["at"], i["number"], i["url"] or ""), reverse=True)
    whole = not reads.bad and bool(sources) and all(s["total"] is not None for s in sources)
    return {"measured_at": pulse._iso(slow["at"]).replace("+00:00", "Z") if slow else None, "seats_known": not reads.bad, "sources": sources,
            "items": items, "total": len(items) if whole else None}


def _list_source(name, reads, asked, failed, now):
    """(fonte, está inteira?) de uma fonte da lista: `reads` são as (hora, leitura) que há, de `asked` pedidas."""
    if not reads:
        return {"id": name, "status": "unmeasured", "as_of": None}, False
    torn = failed or len(reads) < asked or any(_gaps(part) for _, part in reads)
    ages = {_aged(at, now)[0] for at, _ in reads} | ({"degraded"} if torn else set())
    return {"id": name, "status": next(s for s in ("stale", "degraded", "measured") if s in ages),
            "as_of": pulse._iso(min(at for at, _ in reads)).replace("+00:00", "Z")}, not torn


class SeatReads:
    """As leituras que decidem o posto de um card. O posto nasce NÃO medido: `seats` só é `measured` com todas as de NEEDED ditas
    boas e nenhuma ruim. Quem lê algo novo em seats_of, labels_of ou declarations o diz aqui, com `told`: o nome que ninguém
    conhece, se ruim, tira o posto de todo card com dono."""

    NEEDED = ("snapshot", "sessions", "folders", "records", "labels", "role", "dispute", "registry")
    NARROW = ("far-snapshot", "sessions", "folders", "records", "role", "dispute", "registry")   # o Places sabe que cards cada uma atinge

    def __init__(self):
        self.good, self.bad, self.stale = {}, set(), False

    def told(self, name, ok, at=None):
        if ok:
            self.good[name] = at
        else:
            self.bad.add(name)

    def everyone(self):
        """A falha pode mudar o posto de qualquer card com dono?"""
        return bool((self.bad | set(self.NEEDED) - set(self.good)) - set(self.NARROW))

    def source(self, reader):
        """A fonte `seats`; a leitura que falhou leva a hora da última boa."""
        good = set(self.good) - self.bad
        hours = [reader.keep(f"seats-{name}", self.good.get(name), name in good or None)[0] for name in {*self.NEEDED, *self.good, *self.bad}]
        status = ("stale" if self.stale else "measured") if not self.bad and good >= set(self.NEEDED) else "degraded" if good & {"snapshot", "sessions", "labels", "registry"} else "unmeasured"
        oldest = min((h for h in hours if h is not None), default=None)
        return {"id": "seats", "status": status, "as_of": pulse._iso(oldest).replace("+00:00", "Z") if oldest is not None else None}


class Places:
    """O posto de cada card da lista única, e o que não se sabe dele. Aqui o repo com dois postos conta nos dois."""

    def __init__(self, scene, result, reader, core, slow, now, notes=None):
        self.reads, self.reader, self.core, self.ran = SeatReads(), reader, core, {}   # ran: {(pasta, id do ciclo): o card da lista}
        reads = self.reads
        seats, split, mirrors, remote = seats_of(scene, result, reads, notes)
        self.spots = spots_of(scene, result, seats, split)
        wide = {**seats, **{repo: (None, ids[0], ids) for repo, ids in split.items()}}
        self.remote, self.repos = remote, {}
        labels, _, clash = labels_of(scene, wide, core, slow["paths"], result, mirrors, reads=reads)
        self.labels, self.doubted = labels, set(clash) | ({"core"} if "role" in reads.bad else set())
        whole = slow["paths"] is not None and bool(slow.get("members_whole"))
        reads.told("registry", whole, slow["at"])
        self.cycles = CycleHomes(core, slow, self.spots, whole)
        if not whole:   # o rótulo que o owners.tsv dá pelo caminho da pasta depende do registro
            guessed = labels_of(scene, wide, core, None, result, mirrors, guess=True)[0]
            blank = labels_of(scene, wide, core, None, result, mirrors)[0]
            self.doubted |= {name for name in {*guessed, *blank} if guessed.get(name) != blank.get(name)}
        cards, _, _ = declarations(reader, None, now, reads)
        self.told = {key: {repo: d for repo, d in homes.items() if not d["late"]} for key, homes in cards.items()}
        self.unsure = self._unsure(reader, now) if "sessions" in reads.bad else set()
        self.unseen = bool(scene.get("discover")) and "snapshot" not in reads.good   # o posto que o retrato traria pode existir

    @staticmethod
    def _unsure(reader, now):
        """As chaves de card declaradas há menos de 24 h por sessão que não se sabe se vive."""
        alive, work, keys = reader.alive(now)[0], registry(), set()
        limit = _dt.datetime.fromtimestamp(now - DAY_S, _dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        try:
            sids = set(work.sessions()) - set(alive) if work else ()
        except (OSError, work.Fail):   # sem a lista de registros não se sabe que card é: só a fonte o diz
            return keys
        for sid in sids:
            try:
                keys |= {card_key(c["ref"], c["repo"]) for c in work.read(work.path_of(sid)) if c["renewed_at"] >= limit}
            except (OSError, work.Fail):
                pass
        return keys

    def of(self, keys, card, house=None):
        """(postos, `since` da declaração ou None, o posto se sabe?) do card, que responde por qualquer das `keys`.

        `house` é o repo do armazém, quando não é o do core: o card de lá sem dono no título é do posto daquele repo. False é o armazém de
        repo que o registro de posse não conhece: não se sabe se é o do posto ou o de um clone."""
        if self.unsure & keys:
            return [], None, False
        told = [(repo, d["since"]) for key in keys for repo, d in self.told.get(key, {}).items()]
        if told:
            spots = {s for repo, _ in told if repo not in self.remote for s in self.spots.get(repo, ())}
            known = bool(spots) or not (self.unseen or any(repo is None for repo, _ in told))
            return sorted(spots), min(since for _, since in told), known
        if house is False and not card["owners"]:
            return [], None, False
        if house and not card["owners"]:
            spots = sorted(self.spots.get(house, ()))
            return spots, None, bool(spots) or not (self.unseen or self.reads.bad & {"snapshot", "far-snapshot"})
        homes = {repo for owner in card["owners"] for repo in self.labels.get(owner, ())}
        lost = "far-snapshot" in self.reads.bad and not homes - self.remote   # o dono pode ter posto na máquina que não se leu
        if card["owners"] and (self.reads.everyone() or card["owners"] & self.doubted or lost):
            return [], None, False
        return sorted({s for repo in homes for s in self.spots[repo]}), None, True


def kept_stores(core, reader, slow):
    """[(pasta, repo, nome à vista, hora, leitura ou None, falhou?)] dos armazéns dos outros repos, cada um com a última leitura boa dele se
    a de agora faltou; None se nunca se soube quais há. O nome à vista é o do repo, ou a pasta quando dois armazéns o repetem."""
    at, stores, lost = reader.keep("stores", slow.get("stores_at", slow["at"]), slow.get("stores"))
    if stores is None:
        return None
    repos = {name: STORE.fullmatch(name).group(1) for name in stores}
    many = [core.repo, *repos.values()]
    return [(name, repo, repo if many.count(repo) == 1 else name, *reader.keep(f"store-{name}", at, None if lost else stores[name])) for name, repo in repos.items()]


def _listed(core, provider, parts, every, local, local_at, stores, failed, places, now):
    """A lista, a partir do que o project() já juntou: os cards das fontes sem repetição, e o posto de cada um."""
    rows, twins, names, items = {}, {}, {}, []
    marks = {u: card_key(c["ref"], core.repo) for c in every for u in c["uuids"]}   # só o id de envio do local funde: nem título igual, nem o id
    #   do próprio local, que no provider kg é o KG-<n> que outro armazém também usa
    for c in local["cards"] if local else []:   # o local que já subiu é o do provider, também quando a sessão o declarou pelo id local
        if c["sent"] in marks:
            twins[card_key(c["ref"], core.repo)] = marks[c["sent"]]
    for key, twin in twins.items():
        names.setdefault(twin, set()).add(key)
    fresh = [c for c in (local["cards"] if local else []) if card_key(c["ref"], core.repo) not in twins]
    for c in every + fresh:   # a lista em andamento vem antes: o card que mudou de faixa entre as duas vale por ela
        if not c["closed"]:
            rows.setdefault(card_key(c["ref"], core.repo), c)
    cycles, torn, doubt, away = places.cycles, 0, 0, {}   # away: {chave: (casa, repo, id à vista)} dos cards dos outros armazéns
    for name, repo, shown, _, part, _ in stores or ():   # cada armazém numera por si: a chave leva a pasta, e o id à vista leva o repo
        home = cycles.homes.get(repo)   # ciclo, declaração e posto são da casa cujo armazém é este, pelo caminho dela: o clone de mesmo nome é outro
        house = repo if home and core.stores.name_of(home) == name else None if home else False
        for c in part["cards"] if part else ():
            if house:
                cycles.taken.add((home, c["ref"]))
            if twin := marks.get(c["sent"]):
                names.setdefault(twin, set()).update({(c["ref"], repo)} if house else ())
            elif not c["closed"]:
                rows[c["ref"], repo, name] = c
                away[c["ref"], repo, name] = house, repo, f"{shown}/{c['ref']}"
    for key, c in rows.items():   # o card só declarado, que nenhuma das duas fontes trouxe, não é desta lista
        house, store, ref = away.get(key, (None, None, c["ref"]))
        stations, told, known = places.of((set() if store and not house else {key[:2]}) | names.get(key, set()), c, house)
        station = stations[0] if len(stations) == 1 else None
        others = sorted(names.get(key, ()))   # o ciclo pode ter corrido pelo id local
        folder, ran, unsure = (None, None, False) if store and not house else cycles.at(*key[1::-1]) if house else cycles.of([key[0], *(r for r, repo in others if repo in (None, core.repo))], station)
        if not ran and not unsure:
            folder, ran, _ = next((at for r, repo in others if repo not in (None, core.repo) and (at := cycles.at(repo, r))[1]), (None, None, False))
        stage = places.reader.cycles.stage(folder, ran) if ran else None
        if ran and not store:   # o histórico diz a casa num campo próprio: lá o card do outro armazém segue KG-<n>
            places.ran[folder, ran] = c["ref"]
        torn, doubt = torn + (bool(ran) and stage is None), doubt + unsure
        items.append({"ref": _clean(ref, REF_MAX), "title": _clean(c["title"], calls.LABEL_MAX), "state": "in_progress" if told else c["lane"] or "waiting",
                      "priority": c["priority"], "station": station, "since": told or c["since"], "url": card_url(c["url"], provider),
                      **({"stations": stations} if len(stations) > 1 else {}), **({} if known else {"seat_unmeasured": True}), **({"stage": stage[0]} if stage else {}), **({"store": _clean(store, REF_MAX)} if store else {}), **({"cycle_closed": True} if stage and stage[1] else {})})
    items.sort(key=lambda i: (LANES.index(i["state"]), i["priority"] or 5, i["ref"], i["title"]))
    main, main_whole = _list_source(provider, [p[2:] for p in parts if p[3] is not None], 2, failed["provider"], now)
    kg, kg_whole = _list_source("kg", [(local_at, local)] if local else [], 1, failed["kg"], now)
    more = [_list_source("kg:*", [], 1, True, now)] if stores is None else \
        [_list_source(_clean(f"kg:{shown}", REF_MAX), [(at, part)] if part else [], 1, bad, now) for _, _, shown, at, part, bad in stores]
    cycle = {"id": "cycle", "status": "unmeasured" if not cycles.read else "degraded" if torn or doubt or cycles.blind else "measured",
             "as_of": pulse._iso(now).replace("+00:00", "Z") if cycles.read else None,
             **({"unreadable": torn} if torn else {}), **({"ambiguous": doubt} if doubt else {})}
    return {"as_of": min((s["as_of"] for s in (main, kg, *(s for s, _ in more)) if s["as_of"]), default=None), "sources": [main, kg, *(s for s, _ in more), places.reads.source(places.reader), cycle], "items": items,
            "total": len(items) if main_whole and kg_whole and all(whole for _, whole in more) else None, "truncated": any(p[3]["truncated"] for p in parts if p[3])}


def project(scene, result=None, census=None, now=None, operator=False, demo=False, salt=calls.SALT, reader=None, slow=None, listing=False, notes=None):
    """O bloco `work`; com `listing`, só a lista única dos cards (quem a pede é o card_list), ou, com "history", as mudanças de etapa (stage_history). `slow` é a leitura cara já feita (linha de comando e bancada); sem ela, vale a do `reader`."""
    if demo or not operator:
        return unmeasured(calls.DEMO if demo else PUBLIC)
    now = now if now is not None else time.time()
    reader = reader or Reader()
    core, census = reader.core, census or calls.default_census()
    slow, slow_why = (slow, "") if slow is not None else reader.slow()
    slow = slow or {"at": now, "paths": None, "local": None, "logs": {}}
    if reader.live and (fresh := reader.live.local()) and (slow["local"] is None or fresh["at"] >= slow["at"]):
        slow = dict(slow, local=fresh["local"], local_at=fresh["at"])
    if listing:
        others = reader.others()[0] or {"at": now, "stores": None}
        if reader.live and (fresh := reader.live.stores()) and (others["stores"] is None or fresh["at"] >= others["at"]):
            others = fresh
        slow = dict(slow, stores=others["stores"], stores_at=others["at"])
    local_at, failed = slow.get("local_at", slow["at"]), {}
    if listing:
        local_at, kept, failed["kg"] = reader.keep("local", local_at, slow["local"])
        slow = {**slow, "local": kept}
    today = _dt.datetime.fromtimestamp(now, _tz()).strftime("%Y-%m-%d")
    seats, split, mirrors, remote = seats_of(scene, result)
    labels, labels_ok, clash = labels_of(scene, seats, core, slow["paths"], result, mirrors)
    totals = {actor: {"in_progress": None, "ready": None, "prs": None, "merged_24h": None} for actor in [s[1] for s in seats.values()] + [i for ids in split.values() for i in ids]}
    items, told = [], {}

    def add(kind, repo, ref, label, state, since, mark=""):
        station, actor, _ = seats[repo]
        items.append({"id": calls.call_id(salt, f"work-{kind}", f"{mark}{ref}|{actor}"), "kind": kind, "station": station, "actor": actor,
                      "ref": calls.clean(ref, REF_MAX), "label": calls.clean(label, calls.LABEL_MAX), "state": state, "since": since})

    # cards: os do provider mais os locais que ainda não subiram
    live_cards = reader.live.cards() if reader.live else None
    parts = provider_parts(core, reader.files, today, live_cards)
    if listing:
        kept = [(*p[:2], *reader.keep(p[0], *p[2:])) for p in parts]
        parts, failed["provider"] = [p[:4] for p in kept], any(p[4] for p in kept)
    card_src, cards, whole, every = provider_cards(core, parts, now)
    seen = {c["ref"] for c in every}, set().union(*(c["uuids"] for c in every)), {c["title"] for c in every}
    local = slow["local"]
    read_at = _dt.datetime.fromisoformat(card_src["at"]).timestamp() - CARD_SLACK if len(whole) == 2 else None   # só a lista inteira prova ausência
    if local is None:
        local_status, local_why, local_cards, whole = "unmeasured", [f"armazém local: {slow_why or 'não pôde ser lido'}"], [], set()
    else:
        gaps = _gaps(local)
        local_status, local_why = "degraded" if gaps else "measured", [f"armazém local: {g}" for g in gaps]
        local_cards = [c for c in local["cards"] if c["ref"] not in seen[0] and not c["uuids"] & seen[1] and c["title"] not in seen[2]]
        whole = set() if gaps else whole
    by_seat, refs, lost, homeless = {}, set(), 0, set()
    declared, manned, blind = declarations(reader, set(seats) - remote, now)
    known, doing, expired, untitled = {}, set(), set(), 0
    for c in every + (local["cards"] if local else []):
        known.setdefault(card_key(c["ref"], core.repo), c)
    teams = {c["ref"].rpartition("-")[0] for c in every}
    for (ref, repo), homes in declared.items():
        c = known.get((ref, repo))
        if repo is None:   # aberto, o provider o teria na lista; de um time que ela não traz, não se sabe
            seen_at = read_at if ref.rpartition("-")[0] in teams else None
        else:
            seen_at = local_at if repo == core.repo and local is not None and not _gaps(local) else None
        for home, d in homes.items():
            if c["closed"] if c else seen_at is not None and _dt.datetime.fromisoformat(d["renewed"]).timestamp() < seen_at:
                continue
            if d["late"]:
                expired.add(home)
                continue
            untitled += c is None
            doing.add(home)
            by_seat.setdefault(home, {"in_progress": [], "ready": []})["in_progress"].append({"ref": ref, "title": c["title"] if c else ref, "since": d["since"], "declared": True,
                                                                                               "mark": f"{repo}:" if repo not in (None, core.repo) else ""})
            if repo in (None, core.repo):
                refs.add(ref)   # sai do posto do dono do título
    at_seats = {seats[r][1]: "declared" if r in doing else "unmeasured" if r in blind else "expired" if r in expired else "undeclared" for r in manned | doing | blind}
    for c in cards + local_cards:
        if not c["lane"] or c["ref"] in refs:   # o card que mudou de faixa entre os dois caches vale pela em andamento, lida antes
            continue
        refs.add(c["ref"])
        homes = homes_of(c, labels, seats)
        if not homes:
            lost += 1
            homeless |= c["owners"] or {"sem dono"}
        for repo in homes.values():
            by_seat.setdefault(repo, {"in_progress": [], "ready": []})[c["lane"]].append(c)
    if listing:
        places = Places(scene, result, reader, core, slow, now, notes)
        listed = _listed(core, reader.provider or "provider", parts, every, local, local_at, kept_stores(core, reader, slow), failed, places, now)
        return _history(places, listed, now) if listing == "history" else listed
    if local_status != "unmeasured" and card_src["status"] == "unmeasured":   # sobrou só o armazém local
        card_src.update(at=pulse._iso(local_at), age_s=max(0, int(now - local_at)))
    elif local_status == "unmeasured" or (card_src["status"] == "measured" and (local_status != "measured" or not labels_ok or clash)):
        card_src["status"] = "degraded" if local_status == "measured" else local_status   # o pior das duas leituras
    if card_src["at"]:
        local_why += [] if labels_ok else ["os rótulos declarados não foram lidos"]
        local_why += [f"owner_labels que já é de outro posto, contado só lá: {', '.join(clash)}"] if clash else []
        local_why += [f"sem posto na cena: {lost} ({', '.join(sorted(homeless)[:LABELS_SHOWN])}{', …' if len(homeless) > LABELS_SHOWN else ''})"] if lost else []
        local_why += ["desde quando o card está pronto não é medido"]
        local_why += ["há card em andamento sem a hora em que começou"] if any(c["lane"] == "in_progress" and not c["since"] for c in cards + local_cards) else []
    if card_src["at"] and local is not None and local_at < _dt.datetime.fromisoformat(card_src["at"]).timestamp():   # a hora é a da mais velha
        card_src.update(at=pulse._iso(local_at), age_s=max(0, int(now - local_at)))
    local_why += [f"card declarado sem título conhecido: {untitled}"] if untitled else []
    local_why += [f"repo com mais de um posto, sem total: {', '.join(split)}"] if split else []
    card_src["reason"] = "; ".join(x for x in (card_src["reason"], *local_why) if x)
    for repo, (_, actor, _) in seats.items():
        lanes = by_seat.get(repo, {"in_progress": [], "ready": []})
        lanes["in_progress"].sort(key=lambda c: (c["since"] or "~", c["ref"]))
        lanes["ready"].sort(key=lambda c: (c["prio"], c["born"], c["ref"]))
        for lane, shown in (("in_progress", None), ("ready", READY_MAX)):
            if lane in whole and labels_ok:
                totals[actor][lane] = len(lanes[lane])
            for c in lanes[lane][:shown]:
                add("card", repo, c["ref"], c["title"], lane, c["since"], c.get("mark", ""))
                if "declared" in c:
                    told[items[-1]["id"]] = {"since": c["since"]}

    unseated = {"cards": lost, "owners": sorted(homeless), "prs": 0}
    # PRs abertos, de qualquer responsável
    pr_src, rows, scope = calls.read_census(census, now, foreign=False)
    pr_src, opened, lost, torn = _source("pr", *(pr_src[k] for k in ("status", "reason", "at", "age_s"))), {}, 0, 0
    owned = owned_repos(slow.get("owners"), seats)
    fresh, known = live_repos(reader.live, slow, seats, owned)
    rows, live_whole, live_at = live_census(fresh, core, pr_src, rows)
    kept = sum("repo" not in r for r in rows)   # linhas que ainda são do censo: na tela ou na contagem sem posto
    home = {name: repo for repo, repos in owned.items() for names in repos for name in names}   # o repo sem posto vai ao da sessão dona
    for r in rows:
        own = r["ref"].startswith("PR#")
        ref = PR_REF.fullmatch(f"{core.slug}{r['ref'][2:]}" if own else r["ref"])
        repo = r["repo"] if "repo" in r else core.repo if own else ref and ref.group(1).rpartition("/")[2]
        seat = repo if repo in seats else home.get((repo or "").lower())
        if not ref:
            torn += 1
        elif not seat:
            lost += 1
        elif pr_url(*ref.groups()) not in opened.setdefault(repo.lower(), set()):   # o repo pedido duas vezes não conta em dobro
            opened[repo.lower()].add(pr_url(*ref.groups()))
            add("pr", seat, pr_url(*ref.groups()), r["label"], "open", None)
    if scope or live_whole:
        scope = scope or ("UNMEASURED", "0/0")   # sem censo, só se sabe dos repos lidos no GitHub
        asked, foreign = int(scope[1].partition("/")[2]), foreign_repos(census)
        mine = (core.repo or "").lower()
        zero = {mine} | {f.rpartition("/")[2] for f in foreign or ()}   # sem linha, só é zero o repo que o censo pediu e mediu
        if scope[0] != "MEASURED" or asked != 1 + len(foreign or ()):
            zero = {mine} if scope[0] == "MEASURED" else set()
        for repo, (_, actor, _) in seats.items():
            counts = []
            for names in [{repo.lower()}, *owned.get(repo, [])]:   # o total só se sabe com todos os repos do posto medidos
                if names & set(live_whole):   # a lista do GitHub diz se está inteira, e o zero dela é medido
                    counts.append(sum(len(opened.get(name, ())) for name in names) if all(live_whole[x] for x in names & set(live_whole)) else None)
                    continue
                n = sum(len(opened.get(name, ())) for name in names)
                counts.append(n if 0 < n < GH_PAGE or (not n and names & zero) else None)
            totals[actor]["prs"] = None if None in counts or slow.get("owners") is None else sum(counts)
        blind = sorted(seats[r][1] for r in remote if r.lower() not in zero | set(live_whole) and not opened.get(r.lower()))
        pr_src["reason"] += f"; posto de outra máquina com o repo fora do que o censo mediu, sem total: {', '.join(blind)}" if blind else ""
        pr_src["reason"] += "; o censo não diz se o PR é rascunho nem desde quando está aberto"
        if live_whole:
            from_census = [r for r, (_, actor, _) in seats.items() if totals[actor]["prs"] is not None
                           and not all(names & set(live_whole) for names in [{r.lower()}, *owned.get(r, [])])]
            blank = any(totals[actor]["prs"] is None for _, actor, _ in seats.values())
            if not from_census and not kept:   # tudo que sai, item ou total, veio do GitHub: a hora é a da leitura mais velha dele
                state, age, _ = _aged(live_at, now)
                torn_census = blank and pr_src["status"] in ("degraded", "unmeasured") or not all(live_whole.values())
                notes = [f"posto sem total: {', '.join(sorted(actor for _, actor, _ in seats.values() if totals[actor]['prs'] is None))}"] if blank else []
                pr_src.update(status="degraded" if state == "measured" and torn_census else state, at=pulse._iso(live_at), age_s=age, reason="; ".join(notes))
            elif _dt.datetime.fromisoformat(pr_src["at"]).timestamp() > live_at:   # a hora é a da mais velha
                pr_src.update(at=pulse._iso(live_at), age_s=_aged(live_at, now)[1])
            pr_src["reason"] += f"{'; ' if pr_src['reason'] else ''}repos lidos no GitHub: {len(live_whole)}"
    if torn:
        pr_src.update(status="stale" if pr_src["status"] == "stale" else "degraded", reason=f"{pr_src['reason']}; PR sem URL conhecida: {torn}")
        for repo in {core.repo} & set(seats):   # o PR próprio sem o remote do core cai aqui: o total dele não se sabe
            totals[seats[repo][1]]["prs"] = None
    if slow.get("owners") is None and pr_src["status"] != "unmeasured":   # sem ele não se sabe que outros repos são do posto
        pr_src.update(status="stale" if pr_src["status"] == "stale" else "degraded", reason=f"{pr_src['reason']}; registro de posse: {slow_why or 'não pôde ser lido'}")
    if lost:
        pr_src["reason"] += f"; sem posto na cena: {lost}"
    unseated["prs"] = lost

    # merges das últimas 24 h, como o checkout os conhece
    logs = {repo: slow["logs"].get(repo) for repo in seats}
    logs = {repo: live_log(log, fresh.get(known.get(repo))) for repo, log in logs.items()}
    read = {repo: log for repo, log in logs.items() if log}
    if not read:
        merge_src = _source("merge", "unmeasured", slow_why or "nenhum checkout de posto pôde ser lido")
    else:
        late = {repo for repo, log in read.items() if log["fetched"] is None or _aged(log["fetched"], now)[0] != "measured"}
        plain = sum(bool(log["plain"]) for log in read.values())
        cloned = {repo for repo, log in read.items() if not log.get("unread")}
        notes = [f"postos lidos: {len(cloned)} de {len(seats)}"]
        notes += ["registro de posse não lido"] if slow["paths"] is None else []
        notes += [f"sem origin/main atualizado há pouco: {', '.join(sorted(seats[r][1] for r in late))}"] if late else []
        notes += [f"com commit sem número de PR: {plain}"] if plain else []
        notes += ["o merge feito à mão, sem PR, só aparece depois de um fetch"] if any(log.get("live") for log in read.values()) else []
        unread = sorted(seats[r][1] for r in remote if r not in cloned)
        notes += [f"posto de outra máquina sem clone lido nesta, sem total: {', '.join(unread)}"] if unread else []
        stamps = [log["fetched"] for repo, log in read.items() if log["fetched"] is not None and (repo not in late or len(late) == len(read))]
        partial = len(cloned) < len(seats) or slow["paths"] is None or late or plain or any(log["full"] for log in read.values())
        merge_src = _source("merge", "stale" if len(late) == len(read) else "degraded" if partial else "measured", "; ".join(notes),
                            pulse._iso(min(stamps)) if stamps else None, _aged(min(stamps), now)[1] if stamps else None)
        same = {}   # dois checkouts do mesmo remoto são os mesmos merges: contam no posto em dia, ou no que tem o nome do remoto
        for repo in sorted(read, key=lambda r: (r in late, r != (read[r]["slug"] or "").rpartition("/")[2], r)):
            same.setdefault(read[repo]["slug"] or repo, []).append(repo)
        twins = {repo for repos in same.values() for repo in repos[1:]}
        merge_src["reason"] += f"; mesmo remoto de outro posto, contado lá: {', '.join(sorted(seats[r][1] for r in twins))}" if twins else ""
        for repo, log in read.items():
            if repo in twins:
                continue
            recent = sorted((m for m in log["merges"] if m["at"] >= now - DAY_S), key=lambda m: -m["at"])
            totals[seats[repo][1]]["merged_24h"] = None if repo in late or log["plain"] or log["full"] else len(recent)
            for m in recent[:MERGED_MAX]:
                add("merge", repo, m["ref"], m["title"], "merged", pulse._iso(m["at"]).replace("+00:00", "Z"))
    return {"sources": [card_src, pr_src, merge_src], "items": items, "totals": totals, "unseated": unseated,
            "declared": {"items": told, "seats": at_seats},
            "counted_at": {i: seats[repo][1] for repo, ids in mirrors.items() for i in ids}}


def signature(work):
    """O que muda a revisão do /api/state: tudo, menos a idade e a hora de cada fonte. Reler o mesmo dado não redesenha.

    Trocar a fonte (o censo pelo GitHub) com os mesmos números também não: o motivo só conta na fonte não medida, e no PR e no
    merge não contam a ordem nem a hora, que o git e o GitHub dão com um segundo de diferença. O que ficou sem posto entra por `unseated`.
    """
    src = [{k: v for k, v in s.items() if k not in ("age_s", "at") and (k != "reason" or s["status"] == "unmeasured")} for s in work["sources"]]
    cards = [i for i in work["items"] if i["kind"] == "card"]
    rest = sorted(({k: v for k, v in i.items() if k != "since"} for i in work["items"] if i["kind"] != "card"), key=lambda i: (i["ref"], i["id"]))
    return json.dumps([src, cards, rest, work["totals"], work.get("unseated"), work.get("counted_at"), work.get("declared")], ensure_ascii=False, sort_keys=True)


def main(argv):
    paths, census, tsv, repo, operator = [], None, None, None, False
    it = iter(argv)
    try:
        for a in it:
            if a == "--calls":
                census = next(it)
            elif a == "--tsv":
                tsv = next(it)
            elif a == "--repo":
                repo = next(it)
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
        print(f"scene-work: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if defects:
        print(f"scene-work: NOT MEASURED: the scene has {len(defects)} defect(s); run scene_lint.py", file=sys.stderr)
        return 2
    if not operator:
        print(json.dumps(project(scene), ensure_ascii=False))
        return 0
    result, _ = pulse.resolve(scene, tsv or pulse.default_tsv())
    reader = Reader(repo)
    print(json.dumps(project(scene, result, census, operator=True, reader=reader, slow=read_slow(reader.core)), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
