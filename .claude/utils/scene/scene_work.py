#!/usr/bin/env python3
"""scene_work.py: o bloco `work` da cena, o trabalho real de cada posto, com fonte e idade (KG-vps-744, fatia 1).

Uso:
  python3 -I scene_work.py <cena.yaml> [--calls <censo.tsv>] [--tsv <pulse-latest.tsv>] [--repo <checkout do core>] [--operator]

Projeta quatro fontes locais, sem chamar o `gh` nem a rede:
  card        os dois caches que o baton-pulse.sh grava do task manager: backlog-cache-<repo>.json (só os prontos) e
              wip-cache-<repo>.json (só os em andamento). O <repo> do nome sai do git common dir do checkout do core;
  local-card  os cards da queda por cota que ainda não subiram (`quota-fallback.py local.pending`);
  pr          o último censo do decide-census.sh, com PR de qualquer responsável (o bloco calls só leva os do maestro);
  merge       `git log` de origin/main no checkout de cada posto, SEM fetch: a hora da fonte é a do fetch mais antigo. O
              caminho sai do leitor de posse (ownership.sh list), o mesmo que o pulso usa, mais o checkout do core.

Saída: {"sources": [...], "items": [...], "totals": {...}}, na forma de schema/scene-work.v1.schema.json. As regras:
  - fonte ausente, ilegível ou de forma desconhecida é `unmeasured`, sem item; velha é `stale` e mantém os itens; lida em
    parte é `degraded`. No merge, um posto com o fetch velho degrada a fonte, e todos com o fetch velho a deixam `stale`;
  - total que não pôde ser medido é null, nunca 0. Lista cortada no teto, falha de uma das duas fontes de card, repo que o
    censo não mediu e commit em origin/main sem número de PR (não dá para saber se veio de um) deixam o total em null;
  - item sem posto nesta cena não entra: é contado no `reason` da fonte;
  - o dono do card é o prefixo do título («[a/b]» vale para os dois) e o rótulo do posto segue a regra do pulso
    (owners.tsv, senão o nome do repo com e sem `onion-`, e `core` no checkout da fonte). «Pronto» também é o do pulso;
  - card local com o uuid, o id ou o título de um card do provider já subiu, e não conta duas vezes;
  - a visão pública é o PADRÃO: sem item, sem total, e nenhuma fonte é lida. Só `--operator` leva o conteúdo.

Só leitura. Códigos de saída: 0 projetado (o JSON diz o que não foi medido) · 2 uso, ou cena ilegível ou inválida.
"""
import datetime as _dt
import glob
import hashlib
import json
import os
import re
import signal
import stat
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import adapter_baton_pulse as pulse  # noqa: E402
import scene_calls as calls  # noqa: E402
import scene_lint  # noqa: E402

OWNERSHIP = os.path.join(HERE, "..", "orchestration", "ownership.sh")
QUOTA_FALLBACK = os.path.join(HERE, "..", "task-manager", "quota-fallback.py")
KINDS = ("card", "local-card", "pr", "merge")
READY_MAX = MERGED_MAX = 3    # por posto; o total diz o resto
DAY_S = 86400
FILE_MAX = 16 * 1024 * 1024
LOG_MAX = 500                 # commits por repo nas 24 h; no teto, o total do repo é null
GH_PAGE = 100                 # o decide-census.sh lê até 100 PRs por repo: no teto, pode haver mais
SLOW_TTL = 60.0               # segundos entre leituras em segundo plano (medido em 2026-12-26: o local.pending leva 1,4 s)
SLOW_KEEP = 300.0             # leitura mais velha que isto não responde mais
PUBLIC = "não é levada à visão pública"
PENDING = "a primeira leitura ainda está em curso"

# As quatro linhas abaixo são as do baton-pulse.sh, letra por letra; a bancada compara. Mudou lá, muda aqui no mesmo PR.
BL_PREFIX = re.compile(r'^\s*\[([A-Za-z0-9_./, -]+)\]')
BL_READY_TYPES = ('backlog', 'unstarted', 'triage')
WAIT_TITLE = re.compile(r'·\s*maestro\b|bloqueado (?:no|por)\b|\baguard(?:a|am|amos|ando|ar)\b|\besperando\b|janela\s+de\s+observa[cç][aã]o', re.I)
WAIT_DECL = re.compile(r'^\s*(?:[-*]\s*)?(?:aguarda|espera|bloqueado (?:no|por)[^:\n]*|pr[ée]-?registro|janela\s+de\s+observa[cç][aã]o|gatilho)\s*:', re.I | re.M)

MERGE_PR = re.compile(r"Merge pull request #([0-9]{1,9}) from ")
SQUASH_PR = re.compile(r"(.*\S)\s+\(#([0-9]{1,9})\)")


def _source(kind, status, reason="", at=None, age_s=None):
    return {"kind": kind, "status": status, "at": at, "age_s": age_s, "reason": reason}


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


def _run(cmd, cwd, timeout):
    """O stdout em texto, ou None se falhou. No tempo esgotado cai o grupo de processos inteiro."""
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


# ── o checkout do core: dele saem o nome dos caches, o armazém local e o registro de posse ──
class Core:
    """O repo cujo pulso gravou os caches. Sem `path`, o repo onde este arquivo mora; fora de um git, tudo None."""

    def __init__(self, path=None):
        out = _run(["git", "-C", path or HERE, "rev-parse", "--path-format=absolute", "--git-common-dir"], None, 5)
        self.common = (out or "").strip() or None
        self.checkout = os.path.realpath(os.path.dirname(self.common)) if self.common else None
        self.repo = os.path.basename(self.checkout) if self.checkout else None

    def cache(self, name):
        """O caminho que o baton-pulse.sh dá ao cache: <estado>/<name>-<12 do sha256 do git common dir>.json."""
        digest = hashlib.sha256(self.common.encode("utf-8", "surrogateescape")).hexdigest()[:12]
        return os.path.join(os.path.dirname(pulse.default_tsv()), f"{name}-{digest}.json")

    def is_source(self):
        """Sem carimbo .onion-version, é a fonte (a convenção do pulso)."""
        try:
            with open(os.path.join(self.checkout, ".claude", ".onion-version"), encoding="utf-8") as fh:
                role = re.search(r'^\s*role:\s*"?([a-z-]+)', fh.read(), re.M)
            return bool(role) and role.group(1) == "source"
        except (OSError, UnicodeDecodeError):
            return True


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
        waits = WAIT_TITLE.search(title) or (_future(it.get("dueDate"), today) and WAIT_DECL.search(str(it.get("description") or "")))
        lane = "in_progress" if kind == "started" else "ready" if kind in BL_READY_TYPES and not waits else None
        prio = it.get("priority")
        cards.append({"ref": ref, "uuids": {u for u in (it.get("id"), it.get("delivery_uuid")) if isinstance(u, str)}, "title": title,
                      "owners": {o.strip().lower() for o in re.split(r"[/,]", owner.group(1)) if o.strip()} if owner else set(),
                      "lane": lane, "prio": prio if isinstance(prio, int) and 1 <= prio <= 4 else 5,   # 0 é «sem prioridade»
                      "since": _iso_z(it.get("startedAt") if kind == "started" else it.get("createdAt"))})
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


def provider_cards(core, files, now, today):
    """(fonte, cards das duas faixas, faixas medidas por inteiro, tudo que o provider tem)."""
    if not core.common:
        return _source("card", "unmeasured", "não sei de que repo é o cache: suba com --repo"), [], set(), []
    every, whole, cards, worst, reasons, stamps = [], set(), [], [], [], []
    for name, lane, title in (("wip-cache", "in_progress", "em andamento"), ("backlog-cache", "ready", "prontos")):
        mtime, part = files(core.cache(name), today)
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


# ── o que custa caro e roda em segundo plano: posse, armazém local e git log ──
def read_registry(core):
    """{nome da pasta: caminho} dos checkouts do registro de posse, ou None."""
    out = _run(["bash", OWNERSHIP, "list", "--members", os.path.join(core.checkout, "docs/evolution/federation/members.yaml")], None, 10)
    if out is None:
        return None
    rows = [ln.split("\t") for ln in out.splitlines()]
    return {os.path.basename(r[2].rstrip("/")): r[2] for r in rows if len(r) >= 4 and r[2].startswith("/")}


def read_log(path, now):
    """Os PRs mergeados nas últimas 24 h em origin/main, e o que não se soube ler; None se não há git ou origin/main."""
    out = _run(["git", "-C", path, "log", "--first-parent", f"--since=@{int(now) - DAY_S}", f"--max-count={LOG_MAX}",
                "--format=%x1e%ct%x1f%s%x1f%b", "refs/remotes/origin/main", "--"], None, 5)
    common = _run(["git", "-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"], None, 5)
    if out is None or not common:
        return None
    merges, plain, records = [], 0, out.split("\x1e")[1:]
    for rec in records:
        when, subject, body = (rec.split("\x1f", 2) + ["", ""])[:3]
        merge, squash = MERGE_PR.match(subject), SQUASH_PR.fullmatch(subject)
        if merge:
            title = next((ln for ln in body.splitlines() if ln.strip()), subject)
            merges.append({"number": merge.group(1), "at": int(when), "title": title})
        elif squash:
            merges.append({"number": squash.group(2), "at": int(when), "title": squash.group(1)})
        else:
            plain += 1
    fetched = []   # o fetch feito numa worktree grava o FETCH_HEAD na pasta dela
    root = glob.escape(common.strip())
    for name in glob.glob(os.path.join(root, "FETCH_HEAD")) + glob.glob(os.path.join(root, "worktrees", "*", "FETCH_HEAD")):
        try:
            fetched.append(os.stat(name).st_mtime)
        except OSError:
            continue
    return {"merges": merges, "plain": plain, "full": len(records) >= LOG_MAX, "fetched": max(fetched, default=None)}


def read_slow(core, now=None):
    """O que não cabe num pedido: {"at", "paths", "local", "logs"}. Cada parte que falha sai None."""
    now = now if now is not None else time.time()
    if not core.common:
        return {"at": now, "paths": None, "local": None, "logs": {}}
    paths = read_registry(core)
    known = {**(paths or {}), core.repo: core.checkout}
    raw = _run([sys.executable, "-I", "-B", QUOTA_FALLBACK, "none", "py", "/dev/null", "local.pending"], core.checkout, 20)
    today = _dt.datetime.fromtimestamp(now, _tz()).strftime("%Y-%m-%d")
    return {"at": now, "paths": paths, "local": parse_cards(raw, today) if raw is not None else None,
            "logs": {repo: read_log(path, now) for repo, path in known.items()}}


class SlowCache:
    """A leitura cara do servidor: em segundo plano, uma por vez, e o pedido nunca espera por ela.

    Devolve a última, com a hora dela; sem nenhuma, ou acima de SLOW_KEEP, devolve None, e a fonte diz que a leitura está
    em curso. Só lê quando alguém pergunta: sem página aberta, não gasta nada.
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
                self.busy = True
                threading.Thread(target=self._read, args=(now,), daemon=True).start()
            return self.last[1] if self.last and now - self.last[0] < SLOW_KEEP else None


class Reader:
    """O que o servidor guarda entre pedidos."""

    def __init__(self, repo=None):
        self.core, self.files = Core(repo), Files()
        self.slow = SlowCache(lambda: read_slow(self.core))


# ── postos ──
def seats_of(scene, result):
    """{repo: (posto, ator)} dos repos com um posto só nesta máquina."""
    repos = {((a.get("binding") or {}).get("match") or {}).get("repo") for a in scene.get("actors") or []}
    actors = (result or {}).get("actors") or []
    repos |= {a["title"][len("Sessão "):].partition(" · ")[0] for a in actors if a.get("discovered") and a["title"].startswith("Sessão ")}
    live = [a["id"] for a in actors if a.get("class") not in (None, "UNREACHABLE")]
    seats = {}
    for repo in sorted(r for r in repos if isinstance(r, str) and r):
        station, ids = calls.seat_of(repo, scene, result, True)
        if station and ids:   # o mesmo ator que o calls acende: o primeiro do repo com sessão viva
            seats[repo] = (station, next((i for i in live if i in ids), sorted(ids)[0]), ids)
    return seats


def labels_of(seats, core, paths, result):
    """({rótulo: [repos]}, o owners.tsv foi lido?), pela regra do pulso: a linha do owners.tsv vence os derivados."""
    declared, ok = {}, True
    try:
        with open(os.path.join(os.path.dirname(pulse.default_tsv()), "owners.tsv"), encoding="utf-8") as fh:
            rows = [ln.rstrip("\n").split("\t") for ln in fh if ln.strip() and not ln.startswith("#")]
        declared = {r[0]: r[1] for r in rows if len(r) >= 2}
    except FileNotFoundError:
        pass
    except (OSError, UnicodeDecodeError):
        ok = False
    sids = {a["id"]: (a.get("row") or {}).get("ref") for a in (result or {}).get("actors") or []}
    source, labels = bool(core.common) and core.is_source(), {}
    for repo, (_, _, ids) in seats.items():
        own = next((declared[k] for k in [*(sids.get(i) for i in ids), repo, (paths or {}).get(repo)] if k and k in declared), None)
        names = {own} if own else {repo, repo.removeprefix("onion-")} | ({"core"} if source and repo == core.repo else set())
        for name in names:
            labels.setdefault(name.lower(), []).append(repo)
    return labels, ok


def foreign_repos(census):
    """Os repos que o censo pede além do próprio, na mesma pasta dele; None se a lista não se lê."""
    try:
        with open(os.path.join(os.path.dirname(census), "foreign-repos.txt"), encoding="utf-8") as fh:
            return {ln.partition("#")[0].strip().lower() for ln in fh} - {""}
    except (OSError, UnicodeDecodeError):
        return None


# ── projeção ──
def project(scene, result=None, census=None, now=None, operator=False, demo=False, salt=calls.SALT, reader=None, slow=None):
    """O bloco `work`. `slow` é a leitura cara já feita (linha de comando e bancada); sem ela, vale a do `reader`."""
    if demo or not operator:
        return unmeasured(calls.DEMO if demo else PUBLIC)
    now = now if now is not None else time.time()
    reader = reader or Reader()
    core, census = reader.core, census or calls.default_census()
    slow = slow if slow is not None else reader.slow()
    pending, slow = slow is None, slow or {"at": now, "paths": None, "local": None, "logs": {}}
    today = _dt.datetime.fromtimestamp(now, _tz()).strftime("%Y-%m-%d")
    seats = seats_of(scene, result)
    labels, labels_ok = labels_of(seats, core, slow["paths"], result)
    totals = {actor: {"in_progress": None, "ready": None, "prs": None, "merged_24h": None} for _, actor, _ in seats.values()}
    items = []

    def add(kind, repo, ref, label, state, since):
        station, actor, _ = seats[repo]
        items.append({"id": calls.call_id(salt, f"work-{kind}", f"{ref}|{actor}"), "kind": kind, "station": station, "actor": actor,
                      "ref": calls.clean(ref, calls.NAME_MAX), "label": calls.clean(label, calls.LABEL_MAX), "state": state, "since": since})

    # cards: os do provider mais os locais que ainda não subiram
    card_src, cards, whole, every = provider_cards(core, reader.files, now, today)
    seen = {c["ref"] for c in every}, set().union(*(c["uuids"] for c in every)), {c["title"] for c in every}
    local = slow["local"]
    if local is None:
        local_src, local_cards, whole = _source("local-card", "unmeasured", PENDING if pending else "o armazém local não pôde ser lido"), [], set()
    else:
        gaps = _gaps(local)
        local_src = _source("local-card", "degraded" if gaps else "measured", "; ".join(gaps), pulse._iso(slow["at"]), max(0, int(now - slow["at"])))
        local_cards = [c for c in local["cards"] if c["ref"] not in seen[0] and not c["uuids"] & seen[1] and c["title"] not in seen[2]]
        whole = set() if gaps else whole
    by_seat, refs = {}, set()
    for src, group in ((card_src, cards), (local_src, local_cards)):
        lost = 0
        for c in group:
            if not c["lane"] or c["ref"] in refs:   # o card que mudou de faixa entre os dois caches vale pela em andamento, lida antes
                continue
            refs.add(c["ref"])
            homes = {seats[r][1]: r for o in c["owners"] for r in labels.get(o, [])}
            lost += not homes
            for repo in homes.values():
                by_seat.setdefault(repo, {"in_progress": [], "ready": []})[c["lane"]].append(c)
        notes = [f"sem posto na cena: {lost}"] if lost else []
        if not labels_ok and src["status"] != "unmeasured":
            notes.append("os rótulos declarados não foram lidos")
            src["status"] = "degraded" if src["status"] == "measured" else src["status"]
        src["reason"] = "; ".join([x for x in (src["reason"], *notes) if x])
    for repo, (_, actor, _) in seats.items():
        lanes = by_seat.get(repo, {"in_progress": [], "ready": []})
        lanes["in_progress"].sort(key=lambda c: (c["since"] or "~", c["ref"]))
        lanes["ready"].sort(key=lambda c: (c["prio"], c["since"] or "~", c["ref"]))
        for lane, shown in (("in_progress", None), ("ready", READY_MAX)):
            if lane in whole and labels_ok:
                totals[actor][lane] = len(lanes[lane])
            for c in lanes[lane][:shown]:
                add("card", repo, c["ref"], c["title"], lane, c["since"])

    # PRs abertos, de qualquer responsável
    pr_src, rows, scope = calls.read_census(census, now, foreign=False)
    pr_src, opened, lost = {k: pr_src[k] for k in ("status", "at", "age_s", "reason")}, {}, 0
    for r in rows:
        slug, _, number = r["ref"].rpartition("#")
        repo = core.repo if slug == "PR" else slug.rpartition("/")[2]
        if repo in seats:
            opened.setdefault(repo, []).append(r)
            add("pr", repo, f"{repo}#{number}", r["label"], "open", r["since"] if calls.ISO_RE.fullmatch(r["since"]) else None)
        else:
            lost += 1
    if scope:
        asked, foreign = int(scope[1].partition("/")[2]), foreign_repos(census)
        zero = {core.repo} | {f.rpartition("/")[2] for f in foreign or ()}   # sem linha, só é zero o repo que o censo pediu e mediu
        if scope[0] != "MEASURED" or asked != 1 + len(foreign or ()):
            zero = {core.repo} if scope[0] == "MEASURED" else set()
        for repo, (_, actor, _) in seats.items():
            n = len(opened.get(repo, []))
            totals[actor]["prs"] = n if 0 < n < GH_PAGE or (not n and repo in zero) else None
    if lost:
        pr_src["reason"] += f"; sem posto na cena: {lost}"

    # merges das últimas 24 h, como o checkout os conhece
    logs = {repo: slow["logs"].get(repo) for repo in seats}
    read = {repo: log for repo, log in logs.items() if log}
    if not read:
        merge_src = _source("merge", "unmeasured", PENDING if pending else "nenhum checkout de posto pôde ser lido")
    else:
        ages = {repo: _aged(log["fetched"], now)[0] if log["fetched"] is not None else "stale" for repo, log in read.items()}
        old, plain = sum(a != "measured" for a in ages.values()), sum(bool(log["plain"]) for log in read.values())
        notes = [f"postos lidos: {len(read)} de {len(seats)}"]
        notes += ["registro de posse não lido"] if slow["paths"] is None else []
        notes += [f"com o último fetch velho: {old}"] if old else []
        notes += [f"com commit sem número de PR: {plain}"] if plain else []
        stamps = [log["fetched"] for log in read.values() if log["fetched"] is not None]
        partial = len(read) < len(seats) or slow["paths"] is None or old or plain or any(log["full"] for log in read.values())
        merge_src = _source("merge", "stale" if old == len(read) else "degraded" if partial else "measured", "; ".join(notes),
                            pulse._iso(min(stamps)) if stamps else None, _aged(min(stamps), now)[1] if stamps else None)
        for repo, log in read.items():
            recent = sorted((m for m in log["merges"] if m["at"] >= now - DAY_S), key=lambda m: -m["at"])
            totals[seats[repo][1]]["merged_24h"] = None if log["plain"] or log["full"] else len(recent)
            for m in recent[:MERGED_MAX]:
                add("merge", repo, f"{repo}#{m['number']}", m["title"], "merged", pulse._iso(m["at"]).replace("+00:00", "Z"))
    return {"sources": [card_src, local_src, {"kind": "pr", **pr_src}, merge_src], "items": items, "totals": totals}


def signature(work):
    """O que muda a revisão do /api/state: tudo, menos as idades e a hora da leitura do armazém local, que muda a cada minuto."""
    src = [{k: v for k, v in s.items() if k != "age_s" and not (k == "at" and s["kind"] == "local-card")} for s in work["sources"]]
    return json.dumps([src, work["items"], work["totals"]], ensure_ascii=False, sort_keys=True)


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
