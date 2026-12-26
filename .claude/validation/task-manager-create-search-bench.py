#!/usr/bin/env python3
"""Bancada do portão «buscar antes de abrir card» do `tm.sh item.create` (SAC-1233). LOCAL e sem rede.

Roda pela família run_task_manager_create_search_selftests do lint-selftest.sh. Cada caso monta, num diretório
temporário, a árvore mínima (tm.sh, env-check.sh, create-search-gate.py e o executável do provider `kg`, com a kg-ssot
vendorizada por symlink e o .claude/validation do repo por symlink, de onde vem o kg-corpus-grep) e chama o `tm.sh` de
verdade, com o cwd num repo git descartável que tem UM grafo. O recibo da busca vai para um XDG_STATE_HOME temporário.
Os casos de falha e de executável sem busca trocam o kg.py por um executável FALSO (STUB_MODE) que registra o create.

O que a bancada prova: com candidato, recusa e lista (cards e grafos); sem candidato, recusa e pede o --no-match; o
--no-match e o --related gravam no corpo; o --no-match sem ter visto a busca recusa quando há candidato; busca que
falha sai rc 2 sem criar (falha fechada); executável sem search.query declara a lacuna; subtask_create fica fora.
O que NÃO prova: a qualidade da busca no Linear real (medida à parte em 2026-12-14, registrada no card).

Três partes, no molde das bancadas do task manager:
  1. CASOS: pelo tm.sh, um por comportamento;
  2. CÓPIA LIMPA: a árvore copiada roda os casos-alvo dos mutantes e TEM de ficar verde antes de qualquer mutante contar;
  3. MUTANTES: cada um reverte UMA cura na cópia e EXIGE que o caso dela reprove (o primeiro é «sem a busca»).
Saída: `ok   …` por caso verde, `FALHA (n):` no fim com `- …` por vermelho; última linha com as contagens; rc 0 ou 1.
"""
import concurrent.futures
import datetime as dt
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = (sys.argv[1] if len(sys.argv) > 1 else
        subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or os.getcwd())
ROOT = os.path.abspath(ROOT)
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
VENDOR = os.path.join(ROOT, "vendor", "kg-ssot", "tools")
SCRATCH = tempfile.mkdtemp(prefix="tm-create-search-bench-")

SEED_TITLE = "Portão de busca no catálogo de cartões"
GRAPH = """meta:
  id: bancada-busca
nodes:
  - id: Q_ORQUIDEA_VIOLETA
    node_type: question
    status: open
    label: "Orquídea violeta no jardim suspenso da bancada"
edges: []
"""
STUB = r'''import json, os, sys
mode = os.environ.get("STUB_MODE", "ok")
a = sys.argv[1:]
broken = os.environ.get("STUB_FAIL", "")      # o verbo que falha (ou «noop»: o status.transition responde sem fechar)
trail = os.environ.get("STUB_LOG", "") + ".verbs"
def verbs():
    return open(trail, encoding="utf-8").read().split() if os.path.exists(trail) else []
if a[:1] in (["item.read"], ["item.create"], ["comment.add"], ["status.transition"]):
    seen = verbs()
    with open(trail, "a", encoding="utf-8") as fh:
        fh.write(a[0] + "\n")
    if broken == a[0]:
        print("tm (stub): verbo quebrado", file=sys.stderr)
        sys.exit(1)
if a[:1] == ["item.read"]:
    if a[1].startswith("KG-"):      # card local: só o armazém local o conhece
        print("tm (stub): card não encontrado", file=sys.stderr)
        sys.exit(1)
    card = {"identifier": a[1], "title": "Card velho", "state": {"type": "backlog"}, "description": "Origem: achado",
            "priority": 0, "parent": None, "comments": [], "hierarchy": {"subtasks": [], "truncated": False},
            **json.loads(os.environ.get("STUB_CARD", "{}"))}
    for gone in os.environ.get("STUB_CARD_DROP", "").split():
        card.pop(gone)
    if broken == "late" and "item.read" in seen:      # outra troca o fechou entre a leitura e a trava
        card["state"] = {"type": "canceled"}
    if broken == "started" and "item.create" in seen:   # alguém o começou entre a conferência e o fechamento
        card["state"] = {"type": "started"}
    print(json.dumps(card))
    sys.exit(0)
if a[:1] == ["comment.add"]:
    print(json.dumps({"id": "c1"}))
    sys.exit(0)
if a[:1] == ["status.transition"]:
    print(json.dumps({"identifier": a[1], "state": {"type": "backlog" if broken == "noop" else "canceled"}}))
    sys.exit(0)
if a == ["--capabilities"]:
    if mode == "capfail":
        print("tm (stub): capabilities quebrado", file=sys.stderr)
        sys.exit(1)
    caps = "item.create" if mode == "nosearch" else "item.create\nsearch.query"
    if os.environ.get("STUB_LIST"):
        caps += "\nitem.list"
    if broken != "caps":
        caps += "\nitem.read\ncomment.add\nstatus.transition"
    print(caps)
    sys.exit(0)
if a[:1] == ["item.list"]:   # o saldo do freio (SAC-1295): STUB_LIST=pos|neg|fail|trunc
    import datetime as dt
    lm = os.environ.get("STUB_LIST")
    if os.environ.get("STUB_ARGS"):
        with open(os.environ["STUB_ARGS"], "w", encoding="utf-8") as fh:
            fh.write(" ".join(a))
    if lm == "fail":
        print("tm (stub): item.list fora", file=sys.stderr)
        sys.exit(1)
    now = dt.datetime.now(dt.timezone.utc)
    iso = lambda d: (now - dt.timedelta(days=d)).isoformat().replace("+00:00", "Z")
    rows = [{"identifier": f"S-{n}", "createdAt": iso(1), "completedAt": None, "canceledAt": None, "archivedAt": None,
             "state": {"name": "Backlog", "type": "backlog"}} for n in range(3)]
    closed = 1 if lm in ("pos", "trunc") else 5
    rows += [{"identifier": f"C-{n}", "createdAt": iso(30), "completedAt": iso(2), "canceledAt": None,
              "archivedAt": iso(1), "state": {"name": "Done", "type": "completed"}} for n in range(closed)]
    print(json.dumps({"count": len(rows), "truncated": lm == "trunc", "include_archived": "--include-archived" in a,
                      "issues": rows}))
    sys.exit(0)
if a[:1] == ["search.query"]:
    if mode == "fail":
        print("tm (stub): rede fora", file=sys.stderr)
        sys.exit(1)
    if mode == "limitcut":   # termo comum: encheu o --limit pedido, nenhum casa o título
        rows = [{"id": f"x{i}", "name": f"Outra coisa {i}", "status": {"status": "open"}} for i in range(int(a[3]))]
        print(json.dumps({"query": a[1], "count": len(rows), "pages": 1, "truncated": True, "tasks": rows}))
        sys.exit(0)
    if mode == "truncated":
        print(json.dumps({"query": a[1], "count": 0, "pages": 20, "truncated": True, "tasks": []}))
        sys.exit(0)
    print(json.dumps({"query": a[1], "count": 0, "issues": []}))
    sys.exit(0)
if a[:1] == ["item.create"]:
    with open(os.environ["STUB_LOG"], "a", encoding="utf-8") as fh:
        fh.write(json.dumps(a) + "\n")
    print(json.dumps({"identifier": "STUB-1"}))
    sys.exit(0)
print("tm (stub): verbo fora", file=sys.stderr)
sys.exit(2)
'''


def build_tree(dst, stub=False):
    """Árvore mínima com o layout do repo. Devolve o caminho do task-manager copiado."""
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "card-node.py", "quota-fallback.py", "backlog-balance.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    if stub:
        with open(os.path.join(tm, "adapters", "kg.py"), "w", encoding="utf-8") as fh:
            fh.write(STUB)
    else:
        for n in ("kg.py", "kg.capabilities.tsv"):
            shutil.copy2(os.path.join(TM_DIR, "adapters", n), os.path.join(tm, "adapters", n))
        os.makedirs(os.path.join(dst, ".claude", "utils", "kg"))
        shutil.copy2(os.path.join(ROOT, ".claude", "utils", "kg", "yaml_text.py"), os.path.join(dst, ".claude", "utils", "kg"))
        os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
        os.symlink(VENDOR, os.path.join(dst, "vendor", "kg-ssot", "tools"))
    os.symlink(os.path.join(ROOT, ".claude", "validation"), os.path.join(dst, ".claude", "validation"))
    return tm


class World:
    """Um mundo por caso: árvore, armazém kg, repo de grafos (o cwd) e o estado do recibo."""

    def __init__(self, tm=None, stub=None, graph=True, state=None, env=None, key=None):
        self.base = tempfile.mkdtemp(dir=SCRATCH)
        self.key = key      # o texto da chave do alcance (SAC-1655); None = o repo não a tem, como no adotante
        self.extra_env = env or {}
        self.tm = tm or build_tree(os.path.join(self.base, "tree"), stub=bool(stub))
        self.store = os.path.join(self.base, "store")
        self.state = state or os.path.join(self.base, "state")
        self.log = os.path.join(self.base, "stub.log")
        self.stub = stub
        self.repo = os.path.join(self.base, "repo")
        os.makedirs(os.path.join(self.repo, "docs", "graph"))
        os.makedirs(os.path.join(self.repo, "src"))
        where = {True: ("docs", "graph", "bancada-busca.kg.yaml"), False: ("docs", "graph", "LEIAME.md"),
                 "fixture": ("tests", "fixtures", "bancada-busca.kg.yaml")}[graph]
        os.makedirs(os.path.join(self.repo, *where[:-1]), exist_ok=True)
        with open(os.path.join(self.repo, *where), "w", encoding="utf-8") as fh:
            fh.write(GRAPH)
        git = ["git", "-C", self.repo, "-c", "user.email=bench@local", "-c", "user.name=bench"]
        for a in (["init", "-q"], ["add", "."], ["commit", "-qm", "grafo"]):
            subprocess.run(git + a, capture_output=True, check=True)

    def key_path(self):
        return os.path.normpath(os.path.join(self.tm, "..", "..", "..", "ops", "backlog-brake-owners.txt"))

    def put_key(self):
        """Grava (ou tira) a chave na CÓPIA da árvore; a do repo nunca se toca."""
        path = self.key_path()
        if not path.startswith(SCRATCH + os.sep):
            raise RuntimeError(f"a chave só se escreve na cópia: {path}")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if os.path.lexists(path):
            os.remove(path)
        if self.key is not None:
            with open(path, "wb") as fh:
                fh.write(self.key if isinstance(self.key, bytes) else self.key.encode())

    def verbs(self):
        path = self.log + ".verbs"
        if not os.path.exists(path):
            return []
        with open(path, encoding="utf-8") as fh:
            return fh.read().split()

    def refusals_file(self):
        d = os.path.join(self.state, "onion", "backlog-brake")
        names = [n for n in os.listdir(d) if n.endswith(".jsonl")] if os.path.isdir(d) else []
        return os.path.join(d, names[0]) if names else None

    def run(self, *args, direct=False, sub="", origin=True):
        if self.tm != TM_DIR:
            self.put_key()
        env = {k: v for k, v in os.environ.items()
               if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS", "ONION_KG_CORPUS", "STUB_"))}
        env.update({"TASK_MANAGER_PROVIDER": "kg", "TM_ENV_FILE": os.path.join(self.base, "nao-existe.env"),
                    "LC_ALL": "C.UTF-8", "KG_TASKS_ROOT": self.store, "XDG_STATE_HOME": self.state,
                    "STUB_LOG": self.log})
        if self.stub:
            env["STUB_MODE"] = self.stub
        env.update(self.extra_env)
        if origin and not direct and args[:1] == ("item.create",) and "--origin" not in args:
            args = (*args, "--origin", "pedido")   # a origem é obrigatória (SAC-1295); os casos dela passam origin=False
        try:
            # direct=True semeia pelo executável, sem o portão: a semente não é o objeto sob teste, e assim o
            # mutante «sem a busca» morde pela asserção do caso, não por a semente quebrar
            cmd = (["python3", "-I", "-B", os.path.join(self.tm, "adapters", "kg.py")] if direct
                   else ["bash", os.path.join(self.tm, "tm.sh")])
            p = subprocess.run([*cmd, *args], capture_output=True, text=True,
                               errors="replace", env=env, timeout=120, cwd=os.path.join(self.repo, sub))
        except subprocess.TimeoutExpired:
            return 124, None, "timeout"
        try:
            out = json.loads(p.stdout) if p.stdout.strip() else None
        except ValueError:
            out = None
        return p.returncode, out, p.stderr.strip()

    def seed(self):
        rc, out, err = self.run("item.create", "--title", SEED_TITLE, direct=True)
        if rc != 0:
            raise RuntimeError(f"semente rc {rc}: {err[:150]}")

    def cards(self):
        rc, out, err = self.run("item.list", "--with-description")
        if rc != 0 or not isinstance(out, dict):
            raise RuntimeError(f"item.list rc {rc}: {err[:150]}")
        return out.get("issues", [])

    def stub_creates(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log, encoding="utf-8") as fh:
            return [json.loads(line) for line in fh if line.strip()]


def desc_of(w, title):
    row = next((c for c in w.cards() if c.get("title") == title), None)
    return None if row is None else (row.get("description") or "")


# ── casos ────────────────────────────────────────────────────────────────────
def c_origin_missing(tm=None):
    w = World(tm, stub="ok")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra", origin=False)
    if rc != 1 or (out or {}).get("gate") != "create-origin" or "--origin" not in err:
        return f"sem --origin tem de sair rc 1 com gate create-origin: rc {rc}, {out} ({err[:120]})"
    if w.stub_creates():
        return f"sem --origin o card foi criado: {w.stub_creates()}"
    return ""


def c_origin_bad(tm=None):
    w = World(tm, stub="ok")
    for extra in (["--origin", "palpite"], ["--origin", "pedido", "--origin", "achado"],
                  ["--origin", "achado", "--replaces", "x;y"], ["--origin", "subtarefa"]):
        rc, out, err = w.run("item.create", "--title", "Zebra", "--no-match", "zebra", *extra, origin=False)
        if rc != 2:
            return f"{extra}: rc {rc}, esperado 2 ({err[:120]})"
    if w.stub_creates():
        return "origem inválida criou card"
    return ""


def c_origin_writes(tm=None):
    w = World(tm)
    t = "Zebra xilofone quântico"
    w.run("item.create", "--title", t, "--origin", "achado")
    rc, out, err = w.run("item.create", "--title", t, "--description", "corpo", "--no-match", "zebra", "--origin", "achado")
    d = desc_of(w, t)
    if rc != 0 or d is None or "Origem: achado" not in d:
        return f"a origem não foi gravada no corpo: rc {rc}, corpo {d!r} ({err[:120]})"
    return ""


BRAKE_T = "[core] Zebra xilofone quântico"


def c_brake(tm=None):
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"})
    for origin in ("achado", "ideia"):
        for extra in ([], ["--priority", "3"], ["--priority", "low"], ["--state", "Backlog"]):
            rc, out, err = w.run("item.create", "--title", BRAKE_T, "--origin", origin, *extra)
            if rc != 1 or (out or {}).get("gate") != "create-brake" or (out or {}).get("balance_7d") != 2:
                return f"{origin} {extra}: saldo +2 tem de frear (rc 1, gate create-brake): rc {rc}, {out} ({err[:140]})"
    if w.stub_creates():
        return f"o freio recusou e o card foi criado: {w.stub_creates()}"
    return ""


def c_brake_scope(tm=None):
    # fora do alcance do freio: a busca roda (rc 1 do portão de busca, não do freio) e o --no-match cria
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"})
    cases = [(BRAKE_T, ["--origin", "pedido"]), (BRAKE_T, ["--origin", "subtarefa", "--parent", "KG-9"]),
             (BRAKE_T, ["--origin", "achado", "--priority", "2"]), (BRAKE_T, ["--origin", "ideia", "--priority", "urgent"]),
             (BRAKE_T, ["--origin", "achado", "--replaces", "SAC-1"]), ("[brain] Zebra xilofone quântico", ["--origin", "achado"]),
             (BRAKE_T, ["--origin", "achado", "--state", "Todo"]), (BRAKE_T, ["--origin", "achado", "--parent", "KG-9"])]
    for t, extra in cases:
        rc, out, err = w.run("item.create", "--title", t, *extra)
        if (out or {}).get("gate") == "create-brake":
            return f"{t} {extra}: fora do alcance e o freio atuou"
    rc, out, err = w.run("item.create", "--title", BRAKE_T, "--origin", "achado", "--replaces", "SAC-1", "--no-match", "zebra")
    made = json.dumps(w.stub_creates(), ensure_ascii=False)
    if rc != 0 or "Substitui: SAC-1" not in made or "Origem: achado" not in made:
        return f"--replaces tem de criar e gravar «Substitui»: rc {rc}, {made[:200]} ({err[:120]})"
    return ""


def c_brake_balance_ok(tm=None):
    w = World(tm, stub="ok", env={"STUB_LIST": "neg"})
    rc, out, err = w.run("item.create", "--title", BRAKE_T, "--origin", "achado")
    if (out or {}).get("gate") == "create-brake" or rc != 1 or "nenhum candidato" not in err:
        return f"saldo ≤ 0 não freia (segue para a busca): rc {rc}, {out} ({err[:140]})"
    return ""


def c_brake_unmeasured(tm=None):
    for lm in ("fail", "trunc"):
        w = World(tm, stub="ok", env={"STUB_LIST": lm})
        rc, out, err = w.run("item.create", "--title", BRAKE_T, "--origin", "achado", "--no-match", "zebra")
        if rc != 2 or "LACUNA" not in err or w.stub_creates():
            return f"saldo não medido ({lm}) tem de ser LACUNA rc 2 sem criar: rc {rc} ({err[:140]})"
    return ""


def c_brake_nolist(tm=None):
    w = World(tm, stub="ok")
    rc, out, err = w.run("item.create", "--title", BRAKE_T, "--origin", "achado")
    if (out or {}).get("gate") == "create-brake" or "item.list" not in err:
        return f"executável sem item.list: lacuna declarada e sem freio: rc {rc}, {out} ({err[:140]})"
    return ""


def c_balance(tm=None):
    """O medidor do saldo (backlog-balance.py) direto sobre um arquivo: arquivados abertos contam, lista truncada ou sem
    arquivados é NÃO MEDI."""
    bb = os.path.join(tm or TM_DIR, "backlog-balance.py")
    base = tempfile.mkdtemp(dir=SCRATCH)
    def issue(n, created, stype="backlog", closed=None, archived=None):
        return {"identifier": f"B-{n}", "createdAt": created, "completedAt": closed if stype == "completed" else None,
                "canceledAt": closed if stype == "canceled" else None, "archivedAt": archived, "state": {"type": stype}}
    rows = [issue(1, "2026-12-16T00:00:00Z"), issue(2, "2026-12-15T00:00:00Z", archived="2026-12-15T01:00:00Z"),
            issue(3, "2026-11-01T00:00:00Z", "completed", "2026-12-14T00:00:00Z"),
            issue(4, "2026-12-01T00:00:00Z", "canceled", "2026-12-05T00:00:00Z", archived="2026-12-06T00:00:00Z"),
            issue(5, "2026-12-12T00:00:00Z", "started"),
            # provider sem completedAt (o kg local): fecha pela última atualização do card fechado
            {"identifier": "B-6", "createdAt": "2026-11-01T00:00:00Z", "updatedAt": "2026-12-16T00:00:00Z",
             "state": {"type": "completed"}}]
    def run(data):
        f = os.path.join(base, "i.json")
        with open(f, "w", encoding="utf-8") as fh:
            json.dump(data, fh)
        p = subprocess.run(["python3", "-I", "-B", bb, "measure", "--json", "--issues", f, "--now", "2026-12-17T00:00:00Z"],
                           capture_output=True, text=True, timeout=30)
        return p.returncode, (json.loads(p.stdout) if p.returncode == 0 else None), p.stderr
    rc, res, err = run({"issues": rows, "truncated": False, "include_archived": True})
    want = {"open_real": 3, "open_archived": 1, "open_visible": 2, "balance_7d": 1}
    got = {k: (res or {}).get(k) for k in want}
    if rc != 0 or got != want or [(w["created"], w["closed"]) for w in res["weeks"][:2]] != [(3, 2), (0, 1)]:
        return f"saldo errado: rc {rc}, {got} {res and res['weeks'][:2]} ({err[:120]})"
    for bad in ({"issues": rows, "truncated": True, "include_archived": True}, {"issues": rows, "truncated": False},
                {"issues": rows + [{"identifier": "B-9", "createdAt": "ontem", "state": {"type": "backlog"}}],
                 "truncated": False, "include_archived": True}):
        rc, _, err = run(bad)
        if rc != 2 or "NÃO MEDI" not in err:
            return f"lista truncada ou sem arquivados tem de ser NÃO MEDI rc 2: rc {rc} ({err[:120]})"
    # o relógio não se move por ambiente, e --now sem --issues recusa (a medida ao vivo usa a hora real)
    f = os.path.join(base, "i.json")
    with open(f, "w", encoding="utf-8") as fh:
        json.dump({"issues": rows, "truncated": False, "include_archived": True}, fh)
    env = dict(os.environ, BACKLOG_BALANCE_NOW="2100-01-01T00:00:00Z")
    p = subprocess.run(["python3", "-I", "-B", bb, "measure", "--json", "--issues", f], capture_output=True, text=True,
                       timeout=30, env=env)
    if p.returncode != 0 or json.loads(p.stdout).get("measured_at", "").startswith("2100"):
        return f"BACKLOG_BALANCE_NOW moveu o relógio da medida: rc {p.returncode} {p.stdout[:120]}"
    p = subprocess.run(["python3", "-I", "-B", bb, "measure", "--json", "--now", "2026-12-17T00:00:00Z", "--exe-kind",
                        "py", "--exe", "/nonexistent"], capture_output=True, text=True, timeout=30)
    if p.returncode != 2 or "--now só vale com --issues" not in p.stderr:
        return f"--now sem --issues tem de recusar rc 2: rc {p.returncode} ({p.stderr[:120]})"
    return ""


class LocalWorld(World):
    """O saldo com o armazém local (SAC-1653): provider FALSO (o STUB) num arquivo à parte e um armazém local de
    descarte em TM_LOCAL_ROOT, semeado pelo kg.py de verdade. Nunca o armazém real nem a rede."""

    def __init__(self, tm=None, provider="neg"):
        super().__init__(tm)
        self.tm = tm or TM_DIR
        self.local = os.path.join(self.base, "tm-local")
        self.exe = os.path.join(self.base, "provider.py")
        with open(self.exe, "w", encoding="utf-8") as fh:
            fh.write(STUB)
        self.extra_env = {"TM_LOCAL_ROOT": self.local, "STUB_LIST": provider}

    def py(self, script, *args, **env):
        e = {k: v for k, v in os.environ.items()
             if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_", "ONION_KG_CORPUS", "STUB_"))}
        e.update({"TASK_MANAGER_PROVIDER": "kg", "TM_ENV_FILE": os.path.join(self.base, "sem-config"),
                  "LC_ALL": "C.UTF-8", "XDG_STATE_HOME": self.state, "STUB_LOG": self.log, **self.extra_env, **env})
        p = subprocess.run(["python3", "-I", "-B", script, *args], capture_output=True, text=True, env=e, timeout=120,
                           cwd=self.repo)
        return p.returncode, p.stdout, p.stderr.strip()

    def seed_card(self, store, title, **env):
        rc, out, err = self.py(os.path.join(self.tm, "adapters", "kg.py"), "item.create", "--title", title,
                               KG_TASKS_ROOT=store, **env)
        if rc != 0:
            raise RuntimeError(f"semente local rc {rc}: {err[:150]}")
        return json.loads(out)["identifier"]

    def seed_local(self, n=3, sent=0):
        """n cards pendentes e `sent` já enviados (com o id remoto no registro de entrega)."""
        keys = [self.seed_card(os.path.join(self.local, "store"), f"Local {i}") for i in range(n + sent)]
        os.makedirs(os.path.join(self.local, "delivery"))
        for k in keys[n:]:
            with open(os.path.join(self.local, "delivery", f"{k}.json"), "w", encoding="utf-8") as fh:
                json.dump({"remote": "S-0", "status": "sent", "dirty": False}, fh)
        return keys

    def measure(self, *args, exe=None, **env):
        rc, out, err = self.py(os.path.join(self.tm, "backlog-balance.py"), "measure", "--exe-kind", "py", "--exe",
                               exe or self.exe, *args, **env)
        return rc, (json.loads(out) if rc == 0 and "--json" in args else out), err


# Provider que devolve LIST_ROWS e, com MARK_FILE, marca o card local como enviado logo DEPOIS de listar (a corrida do sync)
LISTER = r'''import json, os
print(json.dumps({"truncated": False, "include_archived": True, "issues": json.loads(os.environ["LIST_ROWS"])}))
if os.environ.get("MARK_FILE"):
    with open(os.environ["MARK_FILE"], "w", encoding="utf-8") as fh:
        json.dump({"remote": "S-9", "status": "sent", "dirty": False}, fh)
'''
# kg.py que faz nascer um card no armazém logo depois de listar (a corrida do item.create)
BIRTH = r'''import os, subprocess, sys
r = subprocess.run([sys.executable, "-I", "-B", os.path.join(os.path.dirname(os.path.abspath(__file__)), "kg_real.py"), *sys.argv[1:]])
if sys.argv[1:2] == ["item.list"]:
    with open(os.path.join(os.environ["KG_TASKS_ROOT"], "cards", "kg-99.kg.yaml"), "w", encoding="utf-8") as fh:
        fh.write("nodes: []")
sys.exit(r.returncode)
'''
# o medidor com o teto do local.pending em 1 s
SHORT = """import importlib.util, sys
spec = importlib.util.spec_from_file_location("bb", sys.argv[1])
bb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bb)
bb.LOCAL_TIMEOUT_S = 1
sys.exit(bb.main(["measure", "--json", "--exe-kind", "py", "--exe", sys.argv[2]]))
"""


def _nums(res):
    return tuple((res or {}).get(k) for k in ("open_real", "open_visible", "open_archived", "open_local", "balance_7d"))


def c_local_sum(tm=None):
    w = LocalWorld(tm)
    rc, res, err = w.measure("--json")
    if rc != 0 or _nums(res) != (3, 3, 0, 0, -2) or os.path.exists(w.local):
        return f"sem armazém são zero cards locais, sem erro e sem criar a pasta: rc {rc}, {_nums(res)} ({err[:140]})"
    w.seed_local(3, sent=1)
    rc, res, err = w.measure("--json")
    if rc != 0 or _nums(res) != (6, 6, 0, 3, 1):
        return f"3 pendentes somam e o enviado não conta de novo: rc {rc}, {_nums(res)} ({err[:140]})"
    for extra in ([], ["--pulse"]):
        rc, out, err = w.measure(*extra)
        if rc != 0 or "3 no provider + 3 só no armazém local" not in out or len(out.strip().splitlines()) != 1:
            return f"o texto {extra} tem de dizer as duas fontes numa linha: rc {rc}, {out!r} ({err[:120]})"
    return ""


def c_local_closed(tm=None):
    w = LocalWorld(tm)
    keys = w.seed_local(3)
    rc, _, err = w.py(os.path.join(w.tm, "adapters", "kg.py"), "status.transition", keys[0], "Done",
                      KG_TASKS_ROOT=os.path.join(w.local, "store"))
    if rc != 0:
        raise RuntimeError(f"fechar o card local rc {rc}: {err[:150]}")
    rc, res, err = w.measure("--json")
    week = {k: ((res or {}).get("weeks") or [{}])[0].get(k) for k in ("created", "closed")}
    if rc != 0 or _nums(res) != (5, 5, 0, 2, 0) or week != {"created": 6, "closed": 6}:
        return f"card local fechado entra na saída e sai dos abertos: rc {rc}, {_nums(res)}, semana {week} ({err[:120]})"
    return ""


def c_local_race(tm=None):
    """O card que sobe conta UMA vez: já no provider e ainda não marcado aqui, ou subindo entre as duas leituras."""
    w = LocalWorld(tm)
    key = w.seed_local(1)[0]
    with open(w.exe, "w", encoding="utf-8") as fh:
        fh.write(LISTER)
    entry = os.path.join(w.local, "delivery", f"{key}.json")
    with open(entry, "w", encoding="utf-8") as fh:
        json.dump({"remote": None, "status": "sending", "dirty": False, "uuid": "u-1"}, fh)
    now = subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True, check=True).stdout.strip()
    row = {"id": "u-1", "identifier": "S-9", "createdAt": now, "state": {"type": "backlog"}}
    rc, res, err = w.measure("--json", LIST_ROWS=json.dumps([row]))
    if rc != 0 or _nums(res) != (1, 1, 0, 0, 1):
        return f"envio sem confirmação que chegou ao provider conta uma vez: rc {rc}, {_nums(res)} ({err[:140]})"
    rc, res, err = w.measure("--json", LIST_ROWS="[]", MARK_FILE=entry)
    if rc != 0 or _nums(res) != (1, 1, 0, 1, 1):
        return f"card que sobe entre as duas leituras não some das duas: rc {rc}, {_nums(res)} ({err[:140]})"
    return ""


def c_local_birth(tm=None):
    w = LocalWorld(tm or build_tree(os.path.join(tempfile.mkdtemp(dir=SCRATCH), "tree")))   # troca o kg.py: só em CÓPIA
    w.seed_local(1)
    kg = os.path.join(w.tm, "adapters", "kg.py")
    real = os.path.join(w.tm, "adapters", "kg_real.py")
    os.rename(kg, real)
    try:
        with open(kg, "w", encoding="utf-8") as fh:
            fh.write(BIRTH)
        rc, res, err = w.measure("--json")
    finally:
        os.replace(real, kg)
    if not os.path.exists(os.path.join(w.local, "store", "cards", "kg-99.kg.yaml")):
        return "a corrida não aconteceu: o card do meio da leitura não nasceu"
    if rc != 0 or (res or {}).get("open_local") != 1:
        return f"card que nasce durante a leitura não é «ilegível»: rc {rc}, {_nums(res)} ({err[:140]})"
    return ""


def c_local_timeout(tm=None):
    w = LocalWorld(tm or build_tree(os.path.join(tempfile.mkdtemp(dir=SCRATCH), "tree")))   # troca a peça: só em CÓPIA
    qf = os.path.join(w.tm, "quota-fallback.py")
    with open(qf, encoding="utf-8") as fh:
        saved = fh.read()
    try:
        with open(qf, "w", encoding="utf-8") as fh:
            fh.write("import time\ntime.sleep(20)\n")
        rc, _, err = w.py("-c", SHORT, os.path.join(w.tm, "backlog-balance.py"), w.exe)
    finally:
        with open(qf, "w", encoding="utf-8") as fh:
            fh.write(saved)
    if rc != 2 or "NÃO MEDI" not in err or "armazém local" not in err:
        return f"local.pending que passa do teto tem de ser NÃO MEDI rc 2: rc {rc} ({err[-140:]})"
    return ""


def c_local_brake(tm=None):
    w = LocalWorld(tm)   # só o provider: saldo −2, o freio solta
    w.seed_local(3)      # com o local: saldo +1, o freio segura
    rc, out, err = w.py(os.path.join(w.tm, "create-search-gate.py"), "kg", "py", w.exe, "item.create", "--title",
                        BRAKE_T, "--origin", "achado")
    res = json.loads(out) if out.strip() else {}
    if rc != 1 or res.get("gate") != "create-brake" or res.get("balance_7d") != 1 or w.stub_creates():
        return f"o freio tem de ver o saldo com o local (+1): rc {rc}, {res} ({err[:160]})"
    return ""


def c_local_unreadable(tm=None):
    def bad(w, what, **env):
        rc, _, err = w.measure("--json", **env)
        cached = os.path.isdir(os.path.join(w.state, "onion", "backlog-balance"))
        return "" if rc == 2 and "NÃO MEDI" in err and "armazém local" in err and not cached and len(
            err.splitlines()) == 1 else (
            f"{what} tem de ser NÃO MEDI rc 2, numa linha, sem cache: rc {rc}, cache {cached} ({err[:140]})")
    w = LocalWorld(tm)
    with open(w.local, "w", encoding="utf-8") as fh:   # um ARQUIVO onde o armazém quer uma pasta (vale até para o root)
        fh.write("x")
    msg = bad(w, "armazém que não se lista")
    if msg:
        return msg
    w = LocalWorld(tm)
    os.symlink(os.path.join(w.base, "disco-fora"), w.local)
    msg = bad(w, "raiz que é symlink sem destino")
    if msg:
        return msg
    w = LocalWorld(tm)
    keys = w.seed_local(2)
    entry = os.path.join(w.local, "delivery", f"{keys[0]}.json")
    with open(entry, "w", encoding="utf-8") as fh:
        fh.write("{torto")
    msg = bad(w, "local.pending com rc ≠ 0 e stderr de várias linhas", TM_LOCAL_ORIGIN="!!")
    if msg:
        return msg
    os.remove(entry)
    with open(os.path.join(w.local, "store", "cards", f"{keys[0].lower()}.kg.yaml"), "w", encoding="utf-8") as fh:
        fh.write("nodes: [")   # o item.list do kg pula este card com rc 0
    msg = bad(w, "card local ilegível")
    if msg:
        return msg
    w = LocalWorld(tm)
    key = w.seed_card(os.path.join(w.local, "store"), "Com origem", KG_KEY_ORIGIN="vps")
    if key != "KG-vps-1":
        return f"a semente com origem devia nascer KG-vps-1, nasceu {key}"
    with open(os.path.join(w.local, "store", "cards", "kg-vps-1.kg.yaml"), "w", encoding="utf-8") as fh:
        fh.write("nodes: [")
    return bad(w, "card local KG-<origem>-<n> ilegível")


def c_local_torn(tm=None):
    # troca o quota-fallback.py por saídas tortas: sempre numa CÓPIA da árvore, nunca no TM_DIR do repo
    w = LocalWorld(tm or build_tree(os.path.join(tempfile.mkdtemp(dir=SCRATCH), "tree")))
    qf = os.path.join(w.tm, "quota-fallback.py")
    with open(qf, encoding="utf-8") as fh:
        saved = fh.read()
    try:
        for out in ("{torto", "[]", '{"issues": []}', '{"issues": {}, "unreadable": []}',
                    '{"issues": [7], "unreadable": []}', '{"issues": [{"identifier": "KG-1"}], "unreadable": []}',
                    '{"issues": [{"identifier": "KG-1", "createdAt": "2026-12-26T00:00:00"}], "unreadable": []}',
                    '{"issues": [{"identifier": "KG-1", "createdAt": "2026-12-26T00:00:00Z", "state": "x"}], "unreadable": []}',
                    '{"issues": [{"identifier": "KG-1", "createdAt": "2026-12-26T00:00:00Z", "state": {"type": []}}], "unreadable": []}',
                    '{"issues": [{"identifier": "KG-1", "createdAt": "2026-12-26T00:00:00Z", "updatedAt": "2026-12-26T00:00:00", '
                    '"state": {"type": "completed"}}], "unreadable": []}'):
            with open(qf, "w", encoding="utf-8") as fh:
                fh.write(f"print({out!r})\n")
            rc, _, err = w.measure("--json")
            if rc != 2 or "NÃO MEDI" not in err:
                return f"local.pending torto ({out}) tem de ser NÃO MEDI rc 2: rc {rc} ({err[-140:]})"
    finally:
        with open(qf, "w", encoding="utf-8") as fh:
            fh.write(saved)
    return ""


def c_local_cache(tm=None):
    w = LocalWorld(tm)
    w.seed_local(3)
    w.measure("--json")
    rc, res, err = w.measure("--json", "--max-age", "3600")
    if rc != 0 or not res["source"].startswith("cache") or _nums(res) != (6, 6, 0, 3, 1):
        return f"o cache com a soma tem de valer: rc {rc}, {res} ({err[:120]})"
    d = os.path.join(w.state, "onion", "backlog-balance")
    path = os.path.join(d, os.listdir(d)[0])
    with open(path, encoding="utf-8") as fh:
        old = json.load(fh)
    # sem open_local é a forma gravada antes da soma, ou por um checkout antigo do mesmo repo; as outras são tortas
    before = {k: v for k, v in old.items() if k != "open_local"}
    for bad in (dict(before, open_real=3, open_visible=3, balance_7d=-2), dict(old, open_local=True), dict(old, open_local=-5),
                dict(old, balance_7d=None), dict(old, balance_7d="1"), dict(old, measured_at=5)):
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(bad, fh)
        rc, res, err = w.measure("--json", "--max-age", "3600")
        if rc != 0 or res["source"] != "leitura nova" or _nums(res) != (6, 6, 0, 3, 1):
            return f"cache sem a soma ou torto foi aceito ({_nums(bad)}): rc {rc}, {_nums(res)} {res and res['source']} ({err[-120:]})"
    return ""


def c_local_is_provider(tm=None):
    w = LocalWorld(tm)
    w.seed_local(3)
    kg = os.path.join(w.tm, "adapters", "kg.py")
    rc, res, err = w.measure("--json", exe=kg, KG_TASKS_ROOT=os.path.join(w.local, "store"))
    if rc != 0 or _nums(res) != (3, 3, 0, 0, 3):
        return f"o provider que lê o próprio armazém local não soma duas vezes: rc {rc}, {_nums(res)} ({err[:140]})"
    other = os.path.join(w.base, "outro")
    w.seed_card(other, "Outro armazém, mesmo KG-1")
    rc, res, err = w.measure("--json", exe=kg, KG_TASKS_ROOT=other)
    if rc != 0 or _nums(res) != (4, 4, 0, 3, 4):
        return f"KG-1 de outro armazém é outro card e soma: rc {rc}, {_nums(res)} ({err[:140]})"
    return ""


def c_local_issues(tm=None):
    w = LocalWorld(tm)
    w.seed_local(2)
    bb = os.path.join(w.tm, "backlog-balance.py")
    card = {"createdAt": "2026-12-16T00:00:00Z", "state": {"type": "backlog"}}
    files = {"i.json": {"issues": [dict(card, identifier="B-1")], "truncated": False, "include_archived": True},
             "l.json": {"issues": [dict(card, identifier="KG-1")], "unreadable": []}}
    for n, d in files.items():
        with open(os.path.join(w.base, n), "w", encoding="utf-8") as fh:
            json.dump(d, fh)
    base = ["measure", "--json", "--issues", os.path.join(w.base, "i.json"), "--now", "2026-12-17T00:00:00Z"]
    rc, out, err = w.py(bb, *base)
    if rc != 0 or _nums(json.loads(out)) != (1, 1, 0, None, 1):
        return f"--issues não lê o armazém (open_local null): rc {rc}, {out[:200]} ({err[:120]})"
    rc, out, err = w.py(bb, *base, "--local-issues", os.path.join(w.base, "l.json"))
    if rc != 0 or _nums(json.loads(out)) != (2, 2, 0, 1, 2):
        return f"--local-issues soma o arquivo: rc {rc}, {out[:200]} ({err[:120]})"
    rc, _, err = w.measure("--json", "--local-issues", os.path.join(w.base, "l.json"))
    if rc != 2 or "--local-issues só vale com --issues" not in err:
        return f"--local-issues ao vivo tem de recusar rc 2: rc {rc} ({err[:120]})"
    return ""


def c_candidate(tm=None):
    w = World(tm)
    w.seed()
    rc, out, err = w.run("item.create", "--title", "Catálogo de cartões com portão novo")
    if rc != 1:
        return f"título com candidato saiu rc {rc}, esperado 1 ({err[:120]})"
    ids = [c["id"] for c in ((out or {}).get("candidates") or {}).get("task_manager", [])]
    if "KG-1" not in ids or "KG-1" not in err:
        return f"o candidato KG-1 não foi listado (stdout {ids}, stderr {err[:120]!r})"
    if len(w.cards()) != 1:
        return "o portão recusou e mesmo assim o card foi criado"
    return ""


def c_graph_candidate(tm=None):
    w = World(tm)
    rc, out, err = w.run("item.create", "--title", "Orquídea violeta suspensa")
    graphs = [c["id"] for c in ((out or {}).get("candidates") or {}).get("graphs", [])]
    if rc != 1 or "bancada-busca#Q_ORQUIDEA_VIOLETA" not in graphs:
        return f"o nó do grafo não virou candidato: rc {rc}, grafos {graphs} ({err[:120]})"
    return ""


def c_no_candidate(tm=None):
    w = World(tm)
    w.seed()
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    cands = (out or {}).get("candidates") or {}
    if rc != 1 or cands.get("task_manager") or cands.get("graphs"):
        return f"sem candidato tem de sair rc 1 e lista vazia: rc {rc}, {cands}"
    if "--no-match" not in ((out or {}).get("cure") or ""):
        return f"a cura não pede o --no-match: {(out or {}).get('cure')!r}"
    if len(w.cards()) != 1:
        return "sem --no-match o card foi criado"
    return ""


def c_no_match_writes(tm=None):
    w = World(tm)
    t = "Zebra xilofone quântico"
    w.run("item.create", "--title", t)
    rc, out, err = w.run("item.create", "--title", t, "--description", "corpo", "--no-match", "zebra xilofone")
    d = desc_of(w, t)
    if rc != 0 or d is None or not d.startswith("corpo\n\n") or "Busca antes de abrir: zebra xilofone" not in d:
        return f"--no-match não criou ou não gravou a busca: rc {rc}, corpo {d!r} ({err[:120]})"
    return ""


def c_no_match_unseen(tm=None):
    w = World(tm)
    w.seed()
    t = "Catálogo de cartões com portão novo"
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "catálogo")
    if rc != 1 or desc_of(w, t) is not None or "ainda não viu" not in ((out or {}).get("reason") or ""):
        return f"--no-match sem ter visto a busca, com candidato, tem de recusar: rc {rc} ({err[:120]})"
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "catálogo cartões")
    d = desc_of(w, t)
    if rc != 0 or not d or "Candidatos vistos e descartados: KG-1" not in d:
        return f"com o recibo, o --no-match cria e grava os descartados: rc {rc}, corpo {d!r} ({err[:120]})"
    return ""


def c_receipt_consumed(tm=None):
    w = World(tm)
    t = "Zebra xilofone quântico"
    w.run("item.create", "--title", t)
    rc, _, err = w.run("item.create", "--title", t, "--no-match", "zebra")
    if rc != 0:
        return f"o 1º --no-match devia criar: rc {rc} ({err[:120]})"
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "zebra")
    ids = [c["id"] for c in ((out or {}).get("candidates") or {}).get("task_manager", [])]
    if rc != 1 or "KG-1" not in ids or len(w.cards()) != 1:
        return f"repetir o mesmo --no-match tem de buscar de novo e achar o card que nasceu: rc {rc}, {ids}, cards {len(w.cards())}"
    return ""


def c_ambiguous_args(tm=None):
    w = World(tm)
    for args, why in ((["--title", "zzqq wwkk", "--title", "Zebra xilofone quântico", "--no-match", "x"], "--title repetido"),
                      (["--title=Zebra xilofone quântico", "--no-match", "x"], "--title=valor"),
                      (["--title", "--algo", "--no-match", "x"], "título que começa com --"),
                      (["--title", "Zebra xilofone", "--description", "a", "--description", "b", "--related", "KG-9"], "--description repetida")):
        rc, _, err = w.run("item.create", *args)
        if rc != 2:
            return f"{why}: rc {rc}, esperado 2 ({err[:100]})"
    if w.cards():
        return f"argumento ambíguo criou card: {[c['title'] for c in w.cards()]}"
    return ""


def c_state_unwritable(tm=None):
    w = World(tm)
    with open(w.state, "w", encoding="utf-8") as fh:   # um ARQUIVO onde o recibo quer um diretório
        fh.write("x")
    rc, _, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or "LACUNA" not in err or w.cards():
        return f"estado sem escrita tem de sair rc 2 com a LACUNA e nada criado: rc {rc}, cards {len(w.cards())} ({err[:120]})"
    return ""


def c_related(tm=None):
    w = World(tm)
    w.seed()
    t = "Catálogo de cartões com portão novo"
    rc, out, err = w.run("item.create", "--title", t, "--related", "KG-1,grafo#NO_X")
    d = desc_of(w, t)
    if rc != 0 or d != "Relacionados (busca antes de abrir): KG-1, grafo#NO_X\n\nOrigem: pedido":
        return f"--related não gravou a relação: rc {rc}, corpo {d!r} ({err[:120]})"
    rc, _, _ = w.run("item.create", "--title", "Outro", "--related", "KG-1;rm -rf")
    if rc != 2:
        return f"--related com id inválido saiu rc {rc}, esperado 2"
    return ""


def c_search_fails(tm=None):
    w = World(tm, stub="fail")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    rc2, _, err2 = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or rc2 != 2 or "LACUNA" not in err or "LACUNA" not in err2:
        return f"busca que falha tem de sair rc 2 com a LACUNA: rc {rc}/{rc2} ({err[:100]} | {err2[:100]})"
    if w.stub_creates():
        return f"busca falhou e o card foi criado (falha aberta): {w.stub_creates()}"
    return ""


def c_no_search_capability(tm=None):
    w = World(tm, stub="nosearch")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    gaps = (out or {}).get("gaps") or []
    if rc != 1 or not any("search.query" in g for g in gaps) or "lacuna" not in err:
        return f"executável sem search.query: rc {rc}, lacunas {gaps} ({err[:120]})"
    rc, _, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    made = w.stub_creates()
    if rc != 0 or not made or "Lacuna da busca" not in json.dumps(made, ensure_ascii=False):
        return f"--no-match sem search.query tem de criar com a lacuna no corpo: rc {rc}, {made} ({err[:120]})"
    return ""


def c_subtask_out_of_scope(tm=None):
    w = World(tm)
    w.seed()
    rc, out, err = w.run("hierarchy.subtask_create", "KG-1", "--title", "Filha do catálogo de cartões")
    if rc != 0:
        return f"subtask_create fica fora do portão (a mãe é a relação): rc {rc} ({err[:120]})"
    return ""


def c_graph_from_subdir(tm=None):
    w = World(tm)
    rc, out, err = w.run("item.create", "--title", "Orquídea violeta suspensa", sub="src")
    graphs = [c["id"] for c in ((out or {}).get("candidates") or {}).get("graphs", [])]
    if rc != 1 or "bancada-busca#Q_ORQUIDEA_VIOLETA" not in graphs:
        return f"rodado de uma subpasta, o grafo da raiz não foi buscado: rc {rc}, grafos {graphs} ({err[:120]})"
    return ""


def c_receipt_other_repo(tm=None):
    a = World(tm, graph=False)
    t = "Orquídea violeta suspensa"
    a.run("item.create", "--title", t)            # no repo A, sem grafo, a busca não acha nada
    b = World(tm, state=a.state)                  # o repo B divide o estado da máquina e tem o nó
    rc, out, err = b.run("item.create", "--title", t, "--no-match", "orquidea")
    if rc != 1 or len(b.cards()) != 0:
        return f"o recibo do repo A liberou o --no-match no repo B, que tem candidato: rc {rc} ({err[:120]})"
    return ""


def c_search_truncated(tm=None):
    w = World(tm, stub="truncated")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    rc2, _, err2 = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or rc2 != 2 or "LACUNA" not in err or "truncated" not in err2 or w.stub_creates():
        return f"busca cortada tem de ser LACUNA rc 2, nunca zero: rc {rc}/{rc2}, criados {w.stub_creates()} ({err2[:120]})"
    return ""


def c_capabilities_fails(tm=None):
    w = World(tm, stub="capfail")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or "LACUNA" not in err or w.stub_creates():
        return f"--capabilities que falha tem de ser LACUNA rc 2: rc {rc}, criados {w.stub_creates()} ({err[:120]})"
    return ""


def c_graph_search_fails(tm=None):
    w = World(tm, env={"ONION_KG_CORPUS_FILES": "nao-existe.kg.yaml"})
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or "LACUNA" not in err or len(w.cards()) != 0:
        return f"kg-corpus-grep que falha tem de ser LACUNA rc 2: rc {rc}, cards {len(w.cards())} ({err[:120]})"
    return ""


def c_threshold(tm=None):
    w = World(tm)
    w.seed()   # «Portão de busca no catálogo de cartões»
    rc, out, err = w.run("item.create", "--title", "Catálogo de zebras xilofônicas quânticas")
    tm_c = [c["id"] for c in ((out or {}).get("candidates") or {}).get("task_manager", [])]
    if rc != 1 or tm_c:
        return f"com 4 termos, 1 só casado não é candidato (limiar 2): rc {rc}, candidatos {tm_c}"
    rc, out, err = w.run("item.create", "--title", "Artões xilofônicos")
    tm_c = [c["id"] for c in ((out or {}).get("candidates") or {}).get("task_manager", [])]
    if rc != 1 or tm_c:
        return f"termo casa no INÍCIO da palavra («artoes» não casa «cartoes»): rc {rc}, candidatos {tm_c}"
    return ""


def c_receipt_expired(tm=None):
    w = World(tm)
    w.seed()   # «Portão de busca no catálogo de cartões»: candidato do título abaixo
    t = "Portão catálogo cartões novo"
    w.run("item.create", "--title", t)
    d = os.path.join(w.state, "onion", "tm-create-search")
    for n in os.listdir(d):   # o recibo envelhece 25 h e «esquece» o candidato: vencido, não pode valer
        p = os.path.join(d, n)
        with open(p, encoding="utf-8") as fh:
            r = json.load(fh)
        r["at"], r["task_manager"] = r["at"] - 25 * 3600, []
        with open(p, "w", encoding="utf-8") as fh:
            json.dump(r, fh)
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "portao")
    if rc != 1 or len(w.cards()) != 1:
        return f"recibo vencido (25 h) ainda valeu: o --no-match criou sem buscar de novo: rc {rc} ({err[:120]})"
    return ""

def c_limit_cut(tm=None):
    w = World(tm, stub="limitcut")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    gaps = (out or {}).get("gaps") or []
    if rc != 1 or not any("primeiros foram vistos" in g for g in gaps):
        return f"termo que enche o --limit é lacuna declarada, não bloqueio: rc {rc}, lacunas {gaps} ({err[:120]})"
    rc, _, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 0 or not w.stub_creates():
        return f"com o termo comum o --no-match tem de criar: rc {rc} ({err[:120]})"
    return ""


def c_fixture_only(tm=None):
    w = World(tm, graph="fixture")
    rc, out, err = w.run("item.create", "--title", "Orquídea violeta suspensa")
    gaps = (out or {}).get("gaps") or []
    if rc != 1 or not any("conhecimento" in g for g in gaps):
        return f"repo só com grafo de fixture é lacuna que não bloqueia: rc {rc}, lacunas {gaps} ({err[:120]})"
    rc, _, err = w.run("item.create", "--title", "Orquídea violeta suspensa", "--no-match", "orquidea")
    if rc != 0 or len(w.cards()) != 1:
        return f"repo só com grafo de fixture tem de criar com --no-match: rc {rc} ({err[:120]})"
    return ""


def c_next_step(tm=None):
    """SAC-590: criado o card, o stderr aponta o /engineer:start dele; o stdout segue JSON puro; a recusa não aponta nada."""
    w = World(tm)
    t = "Zebra xilofone quântico"
    _, _, refused = w.run("item.create", "--title", t)
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "zebra xilofone")
    if "/engineer:start" in refused:
        return f"a recusa apontou o próximo passo sem card: {refused[:150]}"
    if rc != 0 or not isinstance(out, dict) or not out.get("identifier"):   # a linha no stdout quebraria o JSON
        return f"o stdout não é o JSON do card: rc {rc}, {out!r} ({err[:120]})"
    if err.splitlines()[-1:] != [f"▶ Próximo: /engineer:start {out['identifier']}"]:
        return f"stderr sem a linha do próximo passo: {err[-200:]!r}"
    return ""


WIDE = "# comentário\nall\n"


def c_wide(tm=None):
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"}, key=WIDE)
    for t in ("[factory] Zebra xilofone quântico", "Zebra xilofone quântico", BRAKE_T):
        rc, out, err = w.run("item.create", "--title", t, "--origin", "achado", "--no-match", "zebra")
        if rc != 1 or (out or {}).get("gate") != "create-brake":
            return f"com a chave o freio vale para «{t}»: rc {rc}, {out} ({err[:140]})"
    if w.stub_creates():
        return f"o freio recusou e o card foi criado: {w.stub_creates()}"
    for extra in (["--origin", "pedido"], ["--origin", "achado", "--priority", "2"], ["--origin", "ideia", "--priority", "urgent"],
                  ["--origin", "subtarefa", "--parent", "KG-9"]):
        rc, out, err = w.run("item.create", "--title", "[factory] Zebra xilofone quântico", *extra)
        if (out or {}).get("gate") != "create-search":
            return f"{extra}: isento, e o freio atuou: rc {rc}, {out} ({err[:140]})"
    return ""


def c_wide_key(tm=None):
    t = ["item.create", "--title", "[factory] Zebra xilofone quântico", "--origin", "achado"]
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"})
    rc, out, err = w.run(*t)
    if (out or {}).get("gate") != "create-search":
        return f"sem a chave o dono de fora não é freado: rc {rc}, {out} ({err[:140]})"
    for bad in ("", "core\n", "ALL\n", "all\nfactory\n", b"\xff\xfe"):
        w.key = bad
        for extra in ([], ["--replaces", "SAC-1"]):
            rc, _, err = w.run(*t, *extra, "--no-match", "zebra")
            if rc != 2 or "LACUNA" not in err or "Traceback" in err or w.stub_creates():
                return f"chave {bad!r} {extra} tem de falhar fechada (rc 2, LACUNA): rc {rc} ({err[-160:]})"
    w.key = None
    w.run("item.list")
    os.symlink(os.path.join(w.base, "sumiu"), w.key_path())
    w.put_key = lambda: None
    rc, _, err = w.run(*t, "--no-match", "zebra")
    os.remove(w.key_path())
    if rc != 2 or "LACUNA" not in err:
        return f"chave que é symlink sem destino tem de falhar fechada: rc {rc} ({err[-160:]})"
    return ""


SECURITY_TITLES = (
    "[factory] Vazamento no xilofone", "Credenciais do xilofone", "CVE-2026-1 no xilofone", "Falha de segurança no xilofone",
    "[factory] Security hole in xylophone", "Token do xilofone no log", "Injeção de comando no xilofone",
    "Chave privada do xilofone", "Chave de API do xilofone", "api_key do xilofone", "Xilofone exposto na rede",
    "Vulnerabilidade no xilofone", "Rota pública expõe o xilofone", "Expor o xilofone", "Auth bypass no xilofone",
    "Reabre o xilofone em bypassPermissions", "Tirar o privilégio do xilofone", "Backdoor no xilofone", "Malware no xilofone",
    "Exploit do xilofone", "Path traversal no xilofone", "SQLi no xilofone", "Execução remota no xilofone",
    "Xilofone sem autenticação", "Falhas de seguranças do xilofone")
PLAIN_TITLES = ("Segredaria do xilofone", "Chave do xilofone", "Tokenizador do xilofone", "Expositor do xilofone",
                "Autenticação do xilofone", "Execução do xilofone")


def _gate_module(tm):
    """O portão da CÓPIA, carregado como módulo: a lista de termos se confere palavra a palavra sem um tm.sh por título."""
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("gate_copy", os.path.join(tm, "create-search-gate.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def c_wide_security(tm=None):
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"}, key=WIDE)
    term = _gate_module(w.tm).security_term
    missed, extra = [t for t in SECURITY_TITLES if not term(t)], [t for t in PLAIN_TITLES if term(t)]
    if missed or extra:
        return f"a lista de termos: de segurança e não casou {missed}; não é e casou {extra}"
    body = ("--description", "Falha de segurança: vaza dados do cliente")
    for t, more in ((SECURITY_TITLES[0], ()), ("[factory] Rota de exportação aberta", body)):
        rc, out, err = w.run("item.create", "--title", t, "--origin", "achado", *more)
        if (out or {}).get("gate") != "create-search" or "card de segurança" not in err:
            return f"«{t}» {more} é de segurança, passa e a saída diz: rc {rc}, {out} ({err[:140]})"
    rc, out, err = w.run("item.create", "--title", PLAIN_TITLES[0], "--origin", "achado")
    if (out or {}).get("gate") != "create-brake" or "segurança é isento" not in err or "--security" not in err:
        return f"a recusa diz que segurança é isenta e como declarar: rc {rc}, {out} ({err[-260:]})"
    w.key = None
    rc, out, _ = w.run("item.create", "--title", "[core] Vazamento no xilofone", "--origin", "achado", *body)
    if (out or {}).get("gate") != "create-brake":
        return f"sem a chave o freio segue como era: rc {rc}, {out}"
    return ""


def c_security_declared(tm=None):
    """--security "<razão>": solta o card sem termo da lista; a razão vai no corpo e no registro, sem contar como recusa."""
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"}, key=WIDE)
    args = ["item.create", "--title", "[factory] Porta do quintal", "--origin", "achado", "--no-match", "quintal"]
    why = "qualquer um lê o painel do cliente"
    for bad in (["--security", "x"], ["--security", "--parent"], ["--security", why, "--security", why]):
        rc, _, err = w.run(*args, *bad)
        if rc != 2 or "Traceback" in err or w.stub_creates():
            return f"declaração torta {bad} tem de sair rc 2, sem criar: rc {rc} ({err[-160:]})"
    rc, out, err = w.run(*args, "--security", why)
    made = json.dumps(w.stub_creates(), ensure_ascii=False)
    if rc != 0 or f"Segurança declarada: {why}" not in made:
        return f"a declaração solta o card e a razão vai no corpo: rc {rc}, {made[:300]} ({err[-160:]})"
    path = w.refusals_file()
    rows = [json.loads(x) for x in open(path, encoding="utf-8")] if path else []
    if [(r.get("security"), r["title"]) for r in rows] != [(why, args[2])]:
        return f"a razão vai no registro, uma vez: {rows}"
    rc, out, err = _balance(w, "measure", "--pulse", "--exe-kind", "py", "--exe", os.path.join(w.tm, "adapters", "kg.py"))
    if rc != 0 or "barrou 0 título(s)" not in out or "torta" in out:
        return f"card declarado não é título barrado nem linha torta: rc {rc}, {out} ({err[:120]})"
    return ""


def c_priority_unknown(tm=None):
    w = World(tm, stub="ok", env={"STUB_LIST": "neg"}, key=WIDE)
    for bad in ("Urgente", "P1", "7"):
        rc, _, err = w.run(*NEW, "--priority", bad)
        if rc != 2 or "não se reconhece" not in err or w.stub_creates():
            return f"--priority {bad} tem de sair rc 2, sem criar: rc {rc} ({err[-160:]})"
    return ""


def _kg_seed(w, title, *args):
    rc, out, err = w.run("item.create", "--title", title, *args, direct=True)
    if rc != 0:
        raise RuntimeError(f"semente rc {rc}: {err[:150]}")
    return out["identifier"]


def _kg_read(w, key):
    rc, out, err = w.run("item.read", key)
    if rc != 0:
        raise RuntimeError(f"item.read {key} rc {rc}: {err[:150]}")
    return out


def c_replaces(tm=None):
    w = World(tm, key=WIDE)
    old = _kg_seed(w, "Girafa antiga", "--description", "corpo\n\nOrigem: achado")
    args = ["item.create", "--title", "Zebra xilofone quântico", "--origin", "achado", "--no-match", "zebra"]
    rc, out, err = w.run(*args)
    if (out or {}).get("gate") != "create-brake":
        return f"a semente deixa o saldo +1, e sem --replaces o freio atua: rc {rc}, {out} ({err[:140]})"
    rc, out, err = w.run(*args, "--replaces", old, *READ)
    new, was = (out or {}).get("identifier"), _kg_read(w, old)
    notes = [c["body"] for c in was["comments"]]
    if rc != 0 or not new or (out.get("replaced") or {}).get("closed") is not True:
        return f"a troca tem de criar e fechar: rc {rc}, {out and out.get('replaced')} ({err[-200:]})"
    if was["state"]["type"] != "canceled" or len(notes) != 1 or new not in notes[0] or "Para reabrir" not in notes[0]:
        return f"o trocado fecha com o motivo e o id do novo: {was['state']}, {notes}"
    if f"tm.sh status.transition {old} Backlog" not in err or f"Substitui: {old}" not in _kg_read(w, new)["description"]:
        return f"a saída diz como reabrir e o corpo grava «Substitui»: {err[-300:]}"
    w.key = None      # sem a chave (o adotante), o --replaces só vai no corpo, como antes
    keep = _kg_seed(w, "Hipopótamo antigo", "--description", "Pedido do maestro")
    rc, out, err = w.run("item.create", "--title", "Ornitorrinco amarelo", "--origin", "achado", "--no-match", "x",
                         "--replaces", keep)
    if rc != 0 or "replaced" in out or _kg_read(w, keep)["state"]["type"] != "backlog":
        return f"sem a chave o --replaces não fecha nada: rc {rc}, {out and out.get('replaced')} ({err[-160:]})"
    return ""


OK_BODY = ("--description", "corpo\n\nOrigem: achado")
NEW = ["item.create", "--title", "Zebra xilofone quântico", "--origin", "achado", "--no-match", "zebra"]
READ = ("--replaced-read", "li o card inteiro, e o novo o cobre")


def _refused(w, key, why, *extra):
    """A troca de `key` tem de ser recusada por `why`, sem criar nem tocar no card."""
    before = len(w.cards())
    rc, out, err = w.run(*NEW, "--replaces", key, *extra)
    if rc != 1 or (out or {}).get("gate") != "create-replaces" or why not in (out or {}).get("reason", ""):
        return f"trocar card que {why} tem de ser recusado (rc 1): rc {rc}, {out} ({err[-160:]})"
    card = _kg_read(w, key)
    if len(w.cards()) != before or card["state"]["type"] == "canceled" or any("troca" in c["body"] for c in card["comments"]):
        return f"a recusa ({why}) criou card ou mexeu no trocado"
    return ""


def c_replaces_refused(tm=None):
    w = World(tm, key=WIDE)
    # semeado na hora: o mutante morre no primeiro que muda, sem pagar os outros
    for why, title, more in (("está em andamento", "Girafa um", ("--state", "In Progress", *OK_BODY)),
                             ("é de segurança («seguranca»", "Falha de segurança na girafa", OK_BODY),
                             ("é de segurança («token»", "Girafa do corpo", ("--description", "O token sai no log\n\nOrigem: achado")),
                             ("tem prioridade 1", "Girafa urgente", ("--priority", "1", *OK_BODY)),
                             ("tem prioridade 2", "Girafa alta", ("--priority", "2", *OK_BODY)),
                             ("já está fechado", "Girafa dois", ("--state", "Done", *OK_BODY))):
        key = _kg_seed(w, title, *more)
        msg = _refused(w, key, why, *READ)      # com a declaração: ela não vence nenhuma destas
        if msg:
            return msg
    rc, _, err = w.run(*NEW, "--replaces", "KG-99")
    if rc != 2 or "não existe ou não se leu" not in err:
        return f"trocado que não existe tem de sair rc 2: rc {rc} ({err[:160]})"
    rc, _, err = w.run(*NEW, "--replaces", key, "--parent", key)
    if rc != 2 or "mãe do card novo" not in err:
        return f"trocar a própria mãe tem de sair rc 2: rc {rc} ({err[:160]})"
    path = w.refusals_file()
    rows = open(path, encoding="utf-8").read().splitlines() if path else []
    if len(rows) != 6 or json.loads(rows[0])["title"] != "Zebra xilofone quântico":
        return f"a recusa da troca também entra no registro: {rows}"
    return ""


def c_replaces_request(tm=None):
    """Pedido do maestro nunca é cancelado, pela origem do card ou de qualquer mãe; a declaração não vence."""
    w = World(tm, key=WIDE)
    asked = _kg_seed(w, "Hiena mãe", "--description", "**Origem:** pedido")
    for extra in ((), READ):
        msg = _refused(w, asked, "é pedido", *extra)
        if msg:
            return msg
    middle = _kg_seed(w, "Hiena do meio", "--parent", asked, *OK_BODY)
    return _refused(w, _kg_seed(w, "Hiena neta", "--parent", middle, *OK_BODY), f"a mãe {asked} é pedido", *READ)


def c_replaces_maestro(tm=None):
    """Quem cita o maestro no corpo ou num comentário também não se troca."""
    w = World(tm, key=WIDE)
    said = _kg_seed(w, "Hiena texto", "--description", "Combinado com os maestros (10/12)\n\nOrigem: achado")
    msg = _refused(w, said, "cita o maestro", *READ)
    if msg:
        return msg
    noted = _kg_seed(w, "Hiena comentada", *OK_BODY)
    w.run("comment.add", noted, "Decisão do maestro (26/12): estreita")
    return _refused(w, noted, "cita o maestro", *READ)


def c_replaces_read(tm=None):
    """A declaração de leitura é exigida sempre, com origem ou sem; torta sai rc 2; a razão vai no comentário."""
    w = World(tm, key=WIDE)
    bare = _kg_seed(w, "Hiena com origem", *OK_BODY)
    msg = _refused(w, bare, "não é de segurança nem pedido do maestro")
    if msg or w.refusals_file():
        return msg or "a flag que falta não é título barrado, e entrou no registro"
    for extra in (["--replaced-read", "--parent"], [*READ, *READ], ["--replaced-read", "ok"]):
        rc, _, err = w.run(*NEW, "--replaces", bare, *extra)
        if rc != 2 or "Traceback" in err:
            return f"--replaced-read torta {extra} tem de sair rc 2: rc {rc} ({err[-160:]})"
    rc, _, err = w.run(*NEW, *READ)
    if rc != 2 or "só vale com --replaces" not in err:
        return f"--replaced-read sem --replaces tem de sair rc 2: rc {rc} ({err[-160:]})"
    rc, out, err = w.run(*NEW, "--replaces", bare, *READ)
    card = _kg_read(w, bare)
    if rc != 0 or card["state"]["type"] != "canceled" or READ[1] not in card["comments"][0]["body"]:
        return f"a declaração solta e a razão vai no comentário: rc {rc}, {card['state']}, {card['comments']} ({err[-160:]})"
    return ""


def c_replaces_late(tm=None):
    """B lê o card aberto, A o troca e sai, B pega a trava livre: B relê e recusa sem criar."""
    w = World(tm, stub="ok", env={"STUB_LIST": "pos", "STUB_FAIL": "late"}, key=WIDE)
    rc, out, err = w.run(*NEW, "--replaces", "S-1", *READ)
    if rc != 1 or (out or {}).get("gate") != "create-replaces" or "já está fechado" not in out["reason"] or w.stub_creates():
        return f"fechado entre a leitura e a trava, recusa sem criar: rc {rc}, {out}, verbos {w.verbs()} ({err[-200:]})"
    return ""


def c_replaces_tree(tm=None):
    """Subtarefa aberta em qualquer nível barra; hierarquia, comentários ou prioridade que não vieram inteiros: rc 2."""
    w = World(tm, key=WIDE)
    top = _kg_seed(w, "Lontra mãe", *OK_BODY)
    mid = _kg_seed(w, "Lontra filha", "--parent", top, "--state", "Done")
    leaf = _kg_seed(w, "Lontra neta", "--parent", mid)
    msg = _refused(w, top, "tem subtarefa aberta (KG-3)", *READ)
    if msg:
        return msg
    w.run("status.transition", leaf, "Done")
    rc, out, err = w.run(*NEW, "--replaces", top, *READ)
    if rc != 0 or not out["replaced"]["closed"]:
        return f"com a neta fechada a troca passa: rc {rc}, {out} ({err[-160:]})"
    done, todo = {"type": "completed"}, {"type": "unstarted"}
    nested = {"subtasks": [{"identifier": "S-2", "state": done, "subtasks": [{"identifier": "S-3", "state": todo, "subtasks": []}]}],
              "truncated": False}
    for card, drop, want in (({"hierarchy": nested}, "", 1), ({"hierarchy": {"subtasks": [], "truncated": True}}, "", 2),
                             ({"hierarchy": {}}, "", 2), ({}, "hierarchy", 2), ({}, "comments", 2), ({}, "priority", 2),
                             ({"priority": {"id": 1, "name": "urgent"}}, "", 1), ({"priority": "P1"}, "", 2),
                             ({"truncated": {"comments": True}}, "", 2)):
        s = World(tm and _stub_copy(tm), stub="ok", key=WIDE,
                  env={"STUB_LIST": "pos", "STUB_CARD": json.dumps(card), "STUB_CARD_DROP": drop})
        rc, out, err = s.run(*NEW, "--replaces", "S-1", *READ)
        if rc != want or s.stub_creates() or "Traceback" in err:
            return f"card {card} sem «{drop}»: rc {rc} (esperado {want}), {out} ({err[-160:]})"
    return ""


def _stub_copy(tm):
    """A mesma árvore (com o mutante, se houver) e o provider FALSO: o caso que usa os dois providers."""
    dst = tempfile.mkdtemp(dir=SCRATCH)
    new = build_tree(os.path.join(dst, "tree"), stub=True)
    for n in ("create-search-gate.py", "backlog-balance.py", "card-node.py", "quota-fallback.py", "tm.sh"):
        shutil.copy2(os.path.join(tm, n), os.path.join(new, n))
    return new


def c_replaces_race(tm=None):
    w = World(tm, key=WIDE)
    old = _kg_seed(w, "Morsa antiga", *OK_BODY)
    w.put_key()
    w.put_key = lambda: None      # a chave já está lá: regravá-la nas três rodadas seria outra corrida
    words = ("Abacaxi", "Berinjela", "Caqui")
    with concurrent.futures.ThreadPoolExecutor(3) as pool:
        got = list(pool.map(lambda t: w.run("item.create", "--title", t, "--origin", "achado", "--no-match", "x",
                                            "--replaces", old, *READ), words))
    notes = _kg_read(w, old)["comments"]
    if sorted(g[0] for g in got) != [0, 1, 1] or len(w.cards()) != 2 or len(notes) != 1:
        return f"três trocas do mesmo card: entra uma e sai um: rc {[g[0] for g in got]}, {len(w.cards())} cards, {len(notes)} comentários"
    return ""


def c_replaces_owner(tm=None):
    w = World(tm, key=WIDE)
    for title, warns in (("[factory] Tatu velho", True), ("Tatu solto", False)):
        old = _kg_seed(w, title, *OK_BODY)
        rc, _, err = w.run(*NEW[:2], "Quati" if warns else "Cutia", *NEW[3:], "--replaces", old, *READ)
        if rc != 0 or ("é de outro dono" in err) is not warns:
            return f"trocar «{title}» {'avisa' if warns else 'não avisa'} do outro dono: rc {rc} ({err[-300:]})"
    return ""


def c_replaces_fails(tm=None):
    args = ["item.create", "--title", "Zebra xilofone quântico", "--origin", "achado", "--no-match", "zebra", "--replaces", "S-1", *READ]
    full = ["item.read", "item.read", "item.create", "item.read", "comment.add", "status.transition"]
    # o que falha, o rc, os verbos que podem ter corrido (a ordem é a prova de que nada fecha antes de o novo nascer)
    for broken, want, trail in (("", 0, full), ("caps", 2, []), ("item.read", 2, full[:1]), ("item.create", 1, full[:3]),
                                ("started", 4, full[:4]), ("comment.add", 4, full[:5]), ("status.transition", 4, full),
                                ("noop", 4, full)):
        w = World(tm, stub="ok", env={"STUB_LIST": "pos", "STUB_FAIL": broken}, key=WIDE)
        rc, out, err = w.run(*args)
        if rc != want or w.verbs() != trail:
            return f"falha em «{broken}»: rc {rc} (esperado {want}), verbos {w.verbs()} ({err[-200:]})"
        if want == 4 and ((out or {}).get("identifier") != "STUB-1" or out["replaced"]["closed"] is not False
                          or "FOI criado" not in err or "Não repita" not in err or "engineer:start" in err):
            return f"falha em «{broken}»: o card novo fica e a saída diz: {out} ({err[-300:]})"
    return ""


def c_replaces_local(tm=None):
    """O trocado mora no armazém local (KG-*) e o novo nasce no provider: o caminho do Linear com a cota cheia."""
    w = LocalWorld(tm or build_tree(os.path.join(tempfile.mkdtemp(dir=SCRATCH), "tree")), provider="pos")
    w.key = WIDE
    w.put_key()
    old = w.seed_local(1)[0]
    rc, out, err = w.py(os.path.join(w.tm, "create-search-gate.py"), "linear", "py", w.exe, "item.create", "--title",
                        "Zebra xilofone quântico", "--origin", "achado", "--no-match", "zebra", "--replaces", old,
                        "--replaced-read", "li o card local")
    _, raw, _ = w.py(os.path.join(w.tm, "adapters", "kg.py"), "item.read", old, KG_TASKS_ROOT=os.path.join(w.local, "store"))
    card = json.loads(raw)
    if rc != 0 or card["state"]["type"] != "canceled" or "STUB-1" not in card["comments"][0]["body"]:
        return f"o card local é trocado e fecha no armazém local: rc {rc}, {card['state']} ({err[-240:]})"
    return ""


def _balance(w, *args, **env):
    e = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_", "STUB_"))}
    e.update({"XDG_STATE_HOME": w.state, "STUB_LOG": w.log, "LC_ALL": "C.UTF-8", **w.extra_env, **env})
    p = subprocess.run(["python3", "-I", "-B", os.path.join(w.tm, "backlog-balance.py"), *args], capture_output=True, text=True,
                       env=e, timeout=60, cwd=w.repo)
    return p.returncode, p.stdout.strip(), p.stderr.strip()


def _hour_before(iso):
    return (dt.datetime.fromisoformat(iso) - dt.timedelta(hours=1)).isoformat()


def c_refusal_log(tm=None):
    w = World(tm, stub="ok", env={"STUB_LIST": "pos"}, key=WIDE)
    exe = ["--exe-kind", "py", "--exe", os.path.join(w.tm, "adapters", "kg.py")]
    rc, out, err = _balance(w, "measure", "--pulse", *exe)
    if rc != 0 or "barrou 0 título(s)" not in out:
        return f"sem registro são zero títulos barrados: rc {rc}, {out} ({err[:120]})"
    for t in ("[factory · viz] Zebra quântica", "[factory · viz]  ZEBRA  quantica", "Girafa"):
        w.run("item.create", "--title", t, "--origin", "achado", "--priority", "low", "--description", "corpo reservado")
    path = w.refusals_file()
    if not path or os.stat(path).st_mode & 0o777 != 0o600:
        return f"o registro de recusas tem de nascer 0600: {path and oct(os.stat(path).st_mode)}"
    with open(path, encoding="utf-8") as fh:
        rows = [json.loads(line) for line in fh]
    if len(rows) != 3 or any(set(x) != {"at", "owner", "origin", "priority", "title"} for x in rows):
        return f"uma linha por recusa, só com os cinco campos: {rows}"
    if [(x["owner"], x["origin"], x["priority"]) for x in rows] != [("factory", "achado", 4)] * 2 + [("-", "achado", 4)]:
        return f"dono, origem ou prioridade errados: {rows}"
    with open(path, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(dict(rows[0], title="Muito velha", at="2026-01-01T00:00:00+00:00")) + "\n")
        fh.write(json.dumps(dict(rows[0], at=_hour_before(rows[0]["at"]))) + "\n")   # o mesmo título, noutra hora
    rc, out, err = _balance(w, "measure", "--pulse", "--max-age", "3600", *exe)   # do cache: a conta é sempre ao vivo
    if rc != 0 or "barrou 2 título(s)" not in out or "card de todo dono" not in out or len(out.splitlines()) != 1:
        return f"o pulso diz 2 títulos em 7 dias (repetido e velho não contam): rc {rc}, {out} ({err[:120]})"
    with open(path, "a", encoding="utf-8") as fh:
        fh.write('{"at": "2026-12-26T0')      # escrita cortada no meio, sem quebra de linha
    w.run("item.create", "--title", "Hiena", "--origin", "achado")
    rc, out, err = _balance(w, "measure", "--pulse", *exe)
    if rc != 0 or "barrou 3 título(s)" not in out or "1 linha(s) torta(s) pulada(s)" not in out:
        return f"a linha cortada se conta e se pula, e a recusa seguinte não cola nela: rc {rc}, {out} ({err[:120]})"
    with open(path, encoding="utf-8") as fh:
        body = fh.read()
    with open(path, "w", encoding="utf-8") as fh:      # a velha na frente, como ficaria com o tempo
        fh.write(json.dumps(dict(rows[0], title="Muito velha", at="2026-01-01T00:00:00+00:00")) + "\n{torta velha\n" + body)
    w.run("item.create", "--title", "Lontra", "--origin", "achado")
    with open(path, encoding="utf-8") as fh:
        kept = fh.read()
    if "torta velha" in kept or kept.count("Muito velha") != 1 or "Lontra" not in kept or "quântica" not in json.loads(
            kept.splitlines()[0])["title"] or os.stat(path).st_mode & 0o777 != 0o600:
        return f"a poda tira o começo velho e guarda o resto, 0600: {kept[:400]}"
    os.remove(path)
    os.mkdir(path)
    rc, out, err = _balance(w, "measure", "--pulse", *exe)
    if rc != 0 or "NÃO MEDIDAS" not in out:
        return f"registro que não se abre não vira zero nem derruba o saldo: rc {rc}, {out} ({err[:120]})"
    return ""


def c_daily(tm=None):
    w = World(tm, stub="ok")
    def card(n, created, prio=0, desc="", closed=None, **kw):
        return {"identifier": n, "createdAt": created, "completedAt": closed, "priority": prio, "description": desc,
                "state": {"type": "completed" if closed else "backlog"}, **kw}
    # 02:30Z do dia 16 ainda é dia 15 em Brasília
    rows = [card("B-1", "2026-12-16T02:30:00Z", 2, "cita «Origem: pedido»\n\nOrigem: achado", "2026-12-16T12:00:00Z"),
            card("B-2", "2026-12-16T12:00:00Z", 1, "Origem: pedido"),
            card("B-3", "2026-12-16T12:00:00Z", 1, "Origem: subtarefa", parent={"identifier": "B-2"}),
            card("B-4", "2026-11-01T12:00:00Z", 4, "", "2026-12-15T12:00:00Z")]
    local = {"issues": [card("KG-1", "2026-12-16T13:00:00Z", 0, "Origem: ideia")], "unreadable": []}
    log = [("2026-12-16T01:00:00+00:00", "Zebra"), ("2026-12-16T12:00:00+00:00", "zebra"), ("2026-12-16T12:01:00+00:00", "Girafa")]
    names = {n: os.path.join(w.base, n) for n in ("i.json", "l.json", "r.jsonl", "none.jsonl")}
    def put(data):
        with open(names["i.json"], "w", encoding="utf-8") as fh:
            json.dump(data, fh)
    put({"issues": rows, "truncated": False, "include_archived": True})
    with open(names["l.json"], "w", encoding="utf-8") as fh:
        json.dump(local, fh)
    with open(names["r.jsonl"], "w", encoding="utf-8") as fh:
        fh.writelines(json.dumps({"at": at, "title": t}) + "\n" for at, t in log)
    base = ["daily", "--days", "3", "--issues", names["i.json"], "--local-issues", names["l.json"], "--now", "2026-12-16T15:00:00Z"]
    rc, out, err = _balance(w, *base, "--json", "--refusals", names["r.jsonl"])
    days = json.loads(out)["days"] if rc == 0 else []
    got = [(d["day"], d["created"], d["closed"], d["balance"], d["refused"]) for d in days]
    if got != [("2026-12-14", 0, 0, 0, None), ("2026-12-15", 1, 1, 0, 1), ("2026-12-16", 2, 1, 1, 1)]:
        return f"recorte por dia errado: rc {rc}, {got} ({err[:160]})"
    last = {g: {n: (c["created"], c["closed"]) for n, c in days[2][g].items()} for g in ("origin", "priority")}
    if last != {"origin": {"achado": (0, 1), "pedido": (1, 0), "ideia": (1, 0)},
                "priority": {"alta": (0, 1), "urgente": (1, 0), "sem prioridade": (1, 0)}}:
        return f"origem ou prioridade erradas no dia: {last}"
    rc, out, err = _balance(w, *base, "--refusals", names["none.jsonl"])
    if rc != 0 or "4 no provider + 1 só no armazém local" not in out:
        return f"o recorte diz as fontes: rc {rc}, {out[:300]} ({err[:120]})"
    if out.count("sem registro") != 3 or "+3/−2 (+1)" not in out.splitlines()[-1]:
        return f"sem registro de recusas o texto não diz zero: rc {rc}, {out[-300:]} ({err[:120]})"
    with open(names["r.jsonl"], "a", encoding="utf-8") as fh:
        fh.write("{torto\n")
    rc, out, err = _balance(w, *base, "--refusals", names["r.jsonl"])
    if rc != 0 or "freio barrou: 1" not in out or "1 linha(s) torta(s)" not in out:
        return f"linha torta se conta e se pula: rc {rc}, {out[-300:]} ({err[:120]})"
    rc, out, err = _balance(w, *base, "--refusals", w.base)
    if rc != 0 or out.count("freio barrou: NÃO MEDI") != 3:
        return f"registro ilegível sai NÃO MEDI: rc {rc}, {out[-300:]} ({err[:120]})"
    rc, out, err = _balance(w, *(base[:5] + base[7:]))
    if rc != 0 or "armazém local não lido" not in out:
        return f"sem o armazém local, o recorte diz que não o leu: rc {rc}, {out[:300]} ({err[:120]})"
    put({"issues": rows, "truncated": True, "include_archived": True})
    rc, _, err = _balance(w, *base)
    if rc != 2 or "NÃO MEDI" not in err:
        return f"lista truncada tem de ser NÃO MEDI rc 2: rc {rc} ({err[:120]})"
    return ""


def c_daily_live(tm=None):
    w = LocalWorld(tm, provider="pos")
    w.seed_local(2)
    seen = os.path.join(w.base, "args")
    bb, exe = os.path.join(w.tm, "backlog-balance.py"), ["--exe-kind", "py", "--exe", w.exe]
    rc, out, err = w.py(bb, "daily", "--json", *exe, STUB_ARGS=seen)
    res = json.loads(out) if rc == 0 else {"days": []}
    if rc != 0 or res["sources"] != {"provider": 4, "local": 2} or len(res["days"]) != 14 or sum(d["created"] for d in res["days"]) != 5:
        return f"14 dias, 3 do provider e 2 do local: rc {rc}, {len(res['days'])} dias ({err[:160]})"
    with open(seen, encoding="utf-8") as fh:
        if "--with-description" not in fh.read():
            return "sem a descrição não há origem: o item.list tem de pedi-la"
    if os.path.isdir(os.path.join(w.state, "onion")):
        return "o daily é só leitura e gravou estado"
    rc, _, err = w.py(bb, "daily", *exe, STUB_LIST="fail")
    if rc != 2 or "NÃO MEDI" not in err:
        return f"provider fora: NÃO MEDI rc 2: rc {rc} ({err[:120]})"
    with open(os.path.join(w.local, "store", "cards", "kg-1.kg.yaml"), "w", encoding="utf-8") as fh:
        fh.write("nodes: [")
    rc, _, err = w.py(bb, "daily", *exe)
    if rc != 2 or "armazém local" not in err:
        return f"armazém local ilegível: NÃO MEDI rc 2: rc {rc} ({err[:120]})"
    return ""


CASES = [
    ("candidate", "título com candidato nos cards: rc 1, lista o id, nada criado", c_candidate),
    ("graph", "título com candidato nos grafos: o nó vira candidato", c_graph_candidate),
    ("nocand", "sem candidato: rc 1 e a cura pede o --no-match", c_no_candidate),
    ("nomatch", "--no-match depois da busca cria e grava «Busca antes de abrir»", c_no_match_writes),
    ("unseen", "--no-match sem ter visto a busca recusa com candidato; com o recibo grava os descartados", c_no_match_unseen),
    ("related", "--related grava a relação no corpo; id inválido sai rc 2", c_related),
    ("consumed", "o recibo vale uma criação: repetir o --no-match busca de novo e acha o card que nasceu", c_receipt_consumed),
    ("ambiguous", "--title/--description repetidos, --title=valor e título que começa com -- saem rc 2 sem criar", c_ambiguous_args),
    ("unwritable", "estado sem escrita: rc 2 com a LACUNA, nada criado", c_state_unwritable),
    ("fails", "busca que falha: rc 2 com a LACUNA e nada criado (falha fechada)", c_search_fails),
    ("nosearch", "executável sem search.query: lacuna declarada, e o --no-match a grava no corpo", c_no_search_capability),
    ("subtask", "hierarchy.subtask_create fica fora do portão", c_subtask_out_of_scope),
    ("subdir", "rodado de uma subpasta, o grafo da raiz do repo é buscado", c_graph_from_subdir),
    ("otherrepo", "o recibo de um repo não libera o --no-match em outro", c_receipt_other_repo),
    ("truncated", "busca cortada no teto de páginas é LACUNA rc 2, nunca zero", c_search_truncated),
    ("capfail", "--capabilities que falha é LACUNA rc 2", c_capabilities_fails),
    ("graphfail", "busca nos grafos que falha é LACUNA rc 2", c_graph_search_fails),
    ("threshold", "limiar de termos e casamento no início da palavra", c_threshold),
    ("expired", "recibo vencido não vale: o --no-match busca de novo", c_receipt_expired),
    ("limitcut", "termo comum que enche o --limit é lacuna declarada e o --no-match cria", c_limit_cut),
    ("fixtureonly", "repo só com grafo de fixture: lacuna que não bloqueia, o --no-match cria", c_fixture_only),
    ("nextstep", "card criado: stderr aponta o /engineer:start dele, stdout segue JSON; recusa não aponta", c_next_step),
    ("origin", "sem --origin: rc 1, gate create-origin, nada criado (SAC-1295)", c_origin_missing),
    ("originbad", "--origin fora da lista, repetida ou --replaces inválido: rc 2", c_origin_bad),
    ("originwrites", "a origem vai no corpo como «Origem: <x>»", c_origin_writes),
    ("brake", "saldo 7 d positivo: card [core] de achado/ideia em prioridade baixa no Backlog é recusado (gate create-brake)", c_brake),
    ("brakescope", "fora do alcance (pedido, subtarefa, P1/P2, --replaces, outro dono, outro estado, --parent) o freio não atua; --replaces grava «Substitui»", c_brake_scope),
    ("brakeok", "saldo ≤ 0: o freio solta e a busca segue", c_brake_balance_ok),
    ("brakefail", "saldo que não se mede (falha ou lista truncada): LACUNA rc 2, nada criado", c_brake_unmeasured),
    ("brakenolist", "executável sem item.list: lacuna declarada, sem freio", c_brake_nolist),
    ("balance", "backlog-balance.py: arquivado aberto conta, semanas e saldo certos; truncada ou sem arquivados = NÃO MEDI", c_balance),
    ("localsum", "o saldo soma os pendentes do armazém local, o enviado não conta de novo, sem armazém é zero (SAC-1653)", c_local_sum),
    ("localclosed", "card local fechado entra na saída da semana e não conta em open_local", c_local_closed),
    ("localrace", "card que sobe conta uma vez: envio sem confirmação e sync entre as duas leituras", c_local_race),
    ("localbirth", "card local que nasce durante a leitura não vira «ilegível»", c_local_birth),
    ("localtimeout", "local.pending que passa do teto: NÃO MEDI rc 2", c_local_timeout),
    ("localbrake", "o freio segura pelo saldo que só é positivo com o armazém local", c_local_brake),
    ("localunread", "armazém que não se lista, rc ≠ 0 ou card local ilegível: NÃO MEDI rc 2, sem cache", c_local_unreadable),
    ("localtorn", "saída torta do local.pending: NÃO MEDI rc 2", c_local_torn),
    ("localcache", "cache gravado sem a soma não vale; com a soma vale", c_local_cache),
    ("localkg", "provider que é o próprio armazém não soma duas vezes; mesmo id de outro armazém soma", c_local_is_provider),
    ("localissues", "--issues não lê o armazém real; --local-issues soma um arquivo e só vale com --issues", c_local_issues),
    ("wide", "com a chave, o freio vale para todo dono e sem prefixo; pedido, P1/P2 e subtarefa seguem isentos (SAC-1655)", c_wide),
    ("widekey", "sem a chave, só [core]; chave vazia, com outro valor, ilegível ou symlink sem destino: LACUNA rc 2", c_wide_key),
    ("widesec", "com a chave, termo de segurança no título ou no corpo passa e a saída diz; palavra inteira; a recusa diz a isenção; sem a chave a lista não vale", c_wide_security),
    ("security", "--security solta o card, com a razão no corpo e no registro, sem contar como recusa; torta sai rc 2", c_security_declared),
    ("prio", "--priority que não se reconhece (Urgente, P1, 7): rc 2, nada criado", c_priority_unknown),
    ("replaces", "com a chave, o --replaces cria, comenta e fecha o trocado e diz como reabrir; sem ela só vai no corpo", c_replaces),
    ("replacesno", "trocado em andamento, fechado, de segurança (título ou corpo), prioridade 1/2, inexistente ou mãe do novo: recusa, e entra no registro", c_replaces_refused),
    ("replacesreq", "pedido nunca é trocado, pela origem do card ou de uma mãe, nem com a declaração", c_replaces_request),
    ("replacessaid", "card que cita o maestro (ou os maestros) no corpo ou num comentário não é trocado", c_replaces_maestro),
    ("replacesread", "a troca exige sempre --replaced-read, torta sai rc 2, e a razão vai no comentário", c_replaces_read),
    ("replaceslate", "trocado fechado por outra troca entre a leitura e a trava: recusa sem criar", c_replaces_late),
    ("replacestree", "subtarefa aberta em qualquer nível barra; hierarquia, comentários ou prioridade incompletos: rc 2", c_replaces_tree),
    ("replacesrace", "três trocas simultâneas do mesmo card: entra uma, sai um, as outras não criam", c_replaces_race),
    ("replacesowner", "trocar card de outro dono avisa", c_replaces_owner),
    ("replacesfail", "nada fecha antes de o novo nascer; fechamento que falha sai rc 4 com o card novo de pé", c_replaces_fails),
    ("replaceslocal", "o trocado do armazém local (KG-*) fecha lá, com o novo no provider", c_replaces_local),
    ("refusals", "cada recusa vira uma linha 0600 com cinco campos; o pulso conta títulos distintos em 7 dias; linha torta se conta e se pula; poda por idade", c_refusal_log),
    ("daily", "daily: dia de Brasília, só sem mãe, origem do pé do corpo, prioridade, recusas por dia, fontes ditas; truncada = NÃO MEDI", c_daily),
    ("dailylive", "daily ao vivo soma provider e local, pede a descrição, não grava; fonte que falha = NÃO MEDI", c_daily_live),
]

# Cada mutante reverte UMA cura na cópia (arquivo, trecho original, trecho mutado) e exige que o caso dele reprove.
MUTANTS = [
    ("sem a busca", "tm.sh", 'if [ "$1" = "item.create" ]; then', 'if false; then', "candidate"),
    ("busca nos cards ignorada", "create-search-gate.py", '        for h in rows:',
     '        for h in []:', "candidate"),
    ("busca nos grafos ignorada", "create-search-gate.py", '        hits = data.get("hits") or []',
     '        hits = []', "graph"),
    ("sem candidato cria direto", "create-search-gate.py",
     '    refuse(rec, "nenhum candidato nos cards nem nos grafos',
     '    create(cn, provider, kind, exe, args, nodes, [], parent)\n    refuse(rec, "nenhum candidato nos cards nem nos grafos', "nocand"),
    ("falha aberta", "create-search-gate.py", '        die(f"LACUNA: a busca falhou', '        return {"title": title, "terms": terms, "task_manager": [], "graphs": [], "gaps": []}\n        die(f"LACUNA: a busca falhou', "fails"),
    ("--no-match sem recibo", "create-search-gate.py", "        if cands and not seen_before:", "        if False:", "unseen"),
    ("recibo reusado", "create-search-gate.py", ", lambda: consume_receipt(rpath))", ")", "consumed"),
    ("--title repetido aceito", "create-search-gate.py", "    if len(hits) > 1:", "    if False:", "ambiguous"),
    ("recibo sem escrita derruba", "create-search-gate.py", "    except OSError as e:\n        die(f\"LACUNA: não consegui gravar", "    except ImportError as e:\n        die(f\"LACUNA: não consegui gravar", "unwritable"),
    ("--no-match não grava", "create-search-gate.py", 'with_footer(args, footer), nodes, [], parent', 'args, nodes, [], parent', "nomatch"),
    ("--related não grava", "create-search-gate.py",
     'with_footer(args, footer), nodes, ids, parent', 'args, nodes, ids, parent', "related"),
    ("grafo só abaixo do cwd", "create-search-gate.py", '["git", "-C", top.stdout.strip(), "ls-files", "*.kg.yaml"]',
     '["git", "-C", root, "ls-files", "*.kg.yaml"]', "subdir"),
    ("recibo sem o repo na chave", "create-search-gate.py", 'f"{provider}\\n{corpus_scope()}\\n{fold(title).strip()}"',
     'f"{provider}\\n{fold(title).strip()}"', "otherrepo"),
    ("busca cortada vira zero", "create-search-gate.py", '        if data.get("truncated"):', '        if False:', "truncated"),
    ("capabilities falha aberta", "create-search-gate.py", '        raise RuntimeError("o executável não respondeu ao --capabilities")',
     '        return []', "capfail"),
    ("grafo falha aberta", "create-search-gate.py",
     '    if read == 0:', '    if False:', "graphfail"),
    ("limiar de 1 termo", "create-search-gate.py", "    return 1 if n <= 2 else 2", "    return 1", "threshold"),
    ("sem início de palavra", "create-search-gate.py", "(?<![0-9a-z])", "", "threshold"),
    ("corte do --limit bloqueia", "create-search-gate.py", "            if len(rows) < TERM_LIMIT:", "            if True:", "limitcut"),
    ("pré-checagem sem o filtro", "create-search-gate.py", '["bash", KG_FIXTURE_PATHS, "--filter-knowledge"], input=ls.stdout',
     '["cat"], input=ls.stdout', "fixtureonly"),
    ("recibo sem prazo", "create-search-gate.py", "        if time.time() - float(r.get(\"at\", 0)) > RECEIPT_TTL_S:",
     "        if False:", "expired"),
    ("próximo passo no stdout", "tm.sh", '/engineer:start ${id}" >&2', '/engineer:start ${id}"', "nextstep"),
    ("sem o próximo passo", "tm.sh", '  [ -z "${id}" ] || echo', '  true || echo', "nextstep"),
    ("origem opcional", "create-search-gate.py", '    if not origin:\n        print(json.dumps({"gate": "create-origin"',
     '    if False:\n        print(json.dumps({"gate": "create-origin"', "origin"),
    ("origem fora da lista aceita", "create-search-gate.py", "    if origin[0] not in ORIGINS:", "    if False:", "originbad"),
    ("origem não grava", "create-search-gate.py", "        if ORIGIN_FOOTER:\n            args = with_footer(args, ORIGIN_FOOTER)\n", "", "originwrites"),
    ("sem freio", "create-search-gate.py", '    if res["balance_7d"] <= 0:', '    if True:', "brake"),
    ("freio ignora a prioridade", "create-search-gate.py", "and _prio(prio) not in (1, 2) and", "and", "brakescope"),
    ("--replaces não solta", "create-search-gate.py", "    if not in_scope or replaces:", "    if not in_scope:", "brakescope"),
    ("freio falha aberta", "create-search-gate.py", '        die(f"LACUNA: o saldo do backlog não se mediu',
     '        return\n        die(f"LACUNA: o saldo do backlog não se mediu', "brakefail"),
    ("truncada vira saldo", "backlog-balance.py", '    if data.get("truncated"):', '    if False:', "brakefail"),
    ("subtarefa solta aceita", "create-search-gate.py", '    if origin[0] == "subtarefa" and parent is None:',
     "    if False:", "originbad"),
    ("fechado sem completedAt some", "backlog-balance.py",
     'i.get("completedAt") or i.get("canceledAt") or i.get("updatedAt")', 'i.get("completedAt") or i.get("canceledAt")',
     "balance"),
    ("data torta derruba", "backlog-balance.py", "    except (ValueError, TypeError, AttributeError) as e:\n        raise Unmeasured",
     "    except ImportError as e:\n        raise Unmeasured", "balance"),
    ("relógio por ambiente", "backlog-balance.py", "    return dt.datetime.now(dt.timezone.utc)",
     '    e = os.environ.get("BACKLOG_BALANCE_NOW")\n    return dt.datetime.fromisoformat(e.replace("Z", "+00:00")) if e else dt.datetime.now(dt.timezone.utc)',
     "balance"),
    ("--now ao vivo aceito", "backlog-balance.py", '        if opts.get("--now") and not opts.get("--issues"):',
     "        if False:", "balance"),
    ("sem item.list derruba", "create-search-gate.py", '    if "item.list" not in caps:', '    if False:', "brakenolist"),
    ("arquivado aberto some", "backlog-balance.py",
     '    opened = [i for i in iss if ((i.get("state") or {}).get("type")) not in CLOSED]',
     '    opened = [i for i in iss if ((i.get("state") or {}).get("type")) not in CLOSED and not i.get("archivedAt")]', "balance"),
    ("local não soma", "backlog-balance.py", 'issues=data["issues"] + extra)', 'issues=data["issues"])', "localsum"),
    ("freio cego ao local", "backlog-balance.py", 'issues=data["issues"] + extra)', 'issues=data["issues"])', "localbrake"),
    ("enviado conta de novo", "quota-fallback.py", 'for c, e in cards.values() if not e.get("remote")]',
     "for c, e in cards.values()]", "localsum"),
    ("fechado local descartado", "backlog-balance.py", "                 if (c[\"identifier\"], c[\"createdAt\"]) not in seen and",
     '                 if (c.get("state") or {}).get("type") not in CLOSED and (c["identifier"], c["createdAt"]) not in seen and', "localclosed"),
    ("open_local conta fechados", "backlog-balance.py", "sum(1 for i in opened if i.get(\"_local\"))",
     'sum(1 for i in iss if i.get("_local"))', "localclosed"),
    ("envio sem confirmação conta duas vezes", "backlog-balance.py", ' and c.get("delivery_uuid") not in there]', "]", "localrace"),
    ("uuid da entrega não sai", "quota-fallback.py", '{**c, "delivery_uuid": e.get("uuid")} for', "c for", "localrace"),
    ("provider lido antes do local", "backlog-balance.py", "        local = _local()\n        data = _list(kind, exe, description)\n",
     "        data = _list(kind, exe, description)\n        local = _local()\n", "localrace"),
    ("disco listado depois da leitura", "quota-fallback.py", "        cards = local.cards()\n        emit(",
     "        cards = local.cards()\n        keys, unreadable = local.on_disk()\n        emit(", "localbirth"),
    ("tempo esgotado vira zero", "backlog-balance.py", '        raise Unmeasured(f"o armazém local não se leu: {e}")',
     '        return {"issues": [], "unreadable": []}', "localtimeout"),
    ("tempo esgotado derruba", "backlog-balance.py",
     '    except (OSError, subprocess.TimeoutExpired) as e:\n        raise Unmeasured(f"o armazém local',
     '    except OSError as e:\n        raise Unmeasured(f"o armazém local', "localtimeout"),
    ("ilegível com origem ignorado", "quota-fallback.py", "for k in keys if KEY_RE.match(", 'for k in keys if k.count("-") == 1 and KEY_RE.match(', "localunread"),
    ("symlink sem destino vira vazio", "quota-fallback.py", " if os.path.islink(self.root) else [])", " if False else [])", "localunread"),
    ("motivo em várias linhas", "backlog-balance.py", "{' '.join(r.stderr.split())[-300:]}", "{r.stderr.strip()[:200]}", "localunread"),
    ("data sem fuso derruba", "backlog-balance.py", "        if any(t and t.tzinfo is None for t in created_ts + closed_ts):",
     "        if False:", "localtorn"),
    ("cache torto aceito: open_local bool", "backlog-balance.py", 'type(c.get("open_local")) is int', 'isinstance(c.get("open_local"), int)', "localcache"),
    ("cache torto aceito: open_local negativo", "backlog-balance.py", ' and c["open_local"] >= 0', "", "localcache"),
    ("cache torto aceito: saldo", "backlog-balance.py", ' and type(c.get("balance_7d")) is int', "", "localcache"),
    ("texto com uma fonte", "backlog-balance.py", 'f"abertos; {where})', 'f"abertos)', "localsum"),
    ("rc do local ignorado", "backlog-balance.py", '    if r.returncode != 0:\n        raise Unmeasured(f"o armazém local',
     '    if r.returncode != 0:\n        return {"issues": [], "unreadable": []}\n        raise Unmeasured(f"o armazém local', "localunread"),
    ("ilegível ignorado", "backlog-balance.py", '    if local["unreadable"]:', "    if False:", "localunread"),
    ("armazém sem acesso vira vazio", "quota-fallback.py", '            return [], [f"{self.root}: {type(e).__name__}"]',
     "            return [], []", "localunread"),
    ("card pulado calado", "quota-fallback.py", "unreadable + sorted(k for k in keys if k not in cards)", "unreadable", "localunread"),
    ("JSON torto do local vira zero", "backlog-balance.py",
     '        raise Unmeasured(f"o armazém local não se leu: local.pending devolveu',
     '        return {"issues": [], "unreadable": []}\n        raise Unmeasured(f"o armazém local não se leu: local.pending devolveu', "localtorn"),
    ("card torto derruba", "backlog-balance.py", "    except (ValueError, TypeError, AttributeError, KeyError) as e:",
     "    except ImportError as e:", "localtorn"),
    ("estado torto derruba", "backlog-balance.py", "    rows = []\n    try:\n", '    rows = []\n    [i for i in iss if ((i.get("state") or {}).get("type")) not in CLOSED]\n    try:\n', "localtorn"),
    ("cache velho aceito", "backlog-balance.py", 'sound = type(c.get("open_local")) is int and c["open_local"] >= 0 and',
     "sound =", "localcache"),
    ("provider kg conta duas vezes", "backlog-balance.py", '(c["identifier"], c["createdAt"]) not in seen and', "", "localkg"),
    ("deduz só pelo id", "backlog-balance.py", '(c["identifier"], c["createdAt"]) not in seen and',
     'c["identifier"] not in {i for i, _ in seen} and', "localkg"),
    ("--issues lê o armazém real", "backlog-balance.py", "        local = None\n", "        local = _local()\n", "localissues"),
    ("--local-issues ao vivo aceito", "backlog-balance.py",
     '        if opts.get("--local-issues") and not opts.get("--issues"):', "        if False:", "localissues"),
    ("chave não alarga", "create-search-gate.py", "    if not wide and not CORE_OWNER.match(title):", "    if not CORE_OWNER.match(title):", "wide"),
    ("alcance largo sem a chave", "create-search-gate.py", "    if not wide and not CORE_OWNER.match(title):", "    if False:", "widekey"),
    ("valor desconhecido aceito", "backlog-balance.py", '    if values != ["all"]:', "    if False:", "widekey"),
    ("chave ilegível vira ausente", "backlog-balance.py", "    except (FileNotFoundError, NotADirectoryError):",
     "    except (FileNotFoundError, NotADirectoryError, UnicodeDecodeError):", "widekey"),
    ("symlink da chave vira ausente", "backlog-balance.py", "        if os.path.islink(OWNERS_KEY):", "        if False:", "widekey"),
    ("alcance falha aberto", "create-search-gate.py", '        die(f"LACUNA: o alcance do freio não se leu',
     '        return False\n        die(f"LACUNA: o alcance do freio não se leu', "widekey"),
    ("segurança freada", "create-search-gate.py", "    if word:\n        print(", "    if False:\n        print(", "widesec"),
    ("segurança por pedaço", "create-search-gate.py", "|brechas?)(?![a-z0-9])", "|brechas?)", "widesec"),
    ("lista curta de segurança", "create-search-gate.py", "segurancas?|insegur[oa]s?|security|", "", "widesec"),
    ("token e chave fora da lista", "create-search-gate.py", "    r\"tokens?|chaves?", "    r\"chaves?", "widesec"),
    ("segurança muda o adotante", "create-search-gate.py", "    word = security_term(title, opt_value(args, \"--description\")[1]) if wide else None",
     "    word = security_term(title, opt_value(args, \"--description\")[1])", "widesec"),
    ("corpo fora do freio", "create-search-gate.py", "security_term(title, opt_value(args, \"--description\")[1])", "security_term(title)", "widesec"),
    ("termos novos fora da lista", "create-search-gate.py", "    r\"exp(?:oe|oem|or|ondo)|exposes?|exposing|bypass[a-z]*|privilegios?|", "    r\"", "widesec"),
    ("recusa calada sobre segurança", "create-search-gate.py", "Card de segurança é isento: se este for", "Se for o caso", "widesec"),
    ("--security não solta", "create-search-gate.py", "    if SECURITY_REASON:\n        print(", "    if False:\n        print(", "security"),
    ("declaração fora do corpo", "create-search-gate.py", "        ORIGIN_FOOTER += f\"", "        str() + f\"", "security"),
    ("declaração fora do registro", "create-search-gate.py", "                log_declared(", "                (lambda *_: None)(", "security"),
    ("declaração conta como recusa", "backlog-balance.py", " if r and r[2])", " if r)", "security"),
    ("prioridade desconhecida vira baixa", "create-search-gate.py", "        raise ValueError(f\"«{v}» não se reconhece\")", "        return 0", "prio"),
    ("troca não fecha", "create-search-gate.py", " if REPLACED else 0\n", " if False else 0\n", "replaces"),
    ("troca fecha sem a chave", "create-search-gate.py", "    if not wide_scope(bb):\n        return None\n", "", "replaces"),
    ("andamento trocado", "create-search-gate.py", "        if state not in REPLACEABLE_STATES:", "        if False:", "replacesno"),
    ("pedido trocado", "create-search-gate.py", '            if "pedido" in bb.origins_in(c.get("description")):', "            if False:", "replacesreq"),
    ("a mãe não se olha", "create-search-gate.py", "        for c in lineage(read, card):", "        for c in [card]:", "replacesreq"),
    ("só a primeira mãe", "create-search-gate.py", '    while out[-1].get("parent"):', '    while out[-1].get("parent") and len(out) < 2:', "replacesreq"),
    ("menção ao maestro ignorada", "create-search-gate.py", "            if MAESTRO.search(text):", "            if False:", "replacessaid"),
    ("maestros no plural ignorado", "create-search-gate.py", "maestros?(?!", "maestro(?!", "replacessaid"),
    ("comentário ignorado", "create-search-gate.py", ', *((n.get("body") or "") for n in c["comments"])]))', "]))", "replacessaid"),
    ("trocado sem a declaração", "create-search-gate.py", "        if not READ_REASON:", "        if False:", "replacesread"),
    ("declaração só do card sem origem", "create-search-gate.py", "        if not READ_REASON:",
     '        if not READ_REASON and not bb.origins_in(card.get("description")):', "replacesread"),
    ("flag que falta conta como barrado", "create-search-gate.py", "        if why != UNREAD:", "        if True:", "replacesread"),
    ("a flag vence o pedido", "create-search-gate.py", "        for c in lineage(read, card):", "        for c in [] if READ_REASON else lineage(read, card):", "replacesreq"),
    ("a razão não se grava", "create-search-gate.py", " if READ_REASON else ''}\"", " if False else ''}\"", "replacesread"),
    ("razão vazia aceita", "create-search-gate.py", '    if values[0].startswith("--") or', "    if False and", "replacesread"),
    ("--replaced-read solta aceita", "create-search-gate.py", "    if values and not replaces:", "    if False:", "replacesread"),
    ("urgente trocado", "create-search-gate.py", "        if prio in (1, 2):", "        if False:", "replacesno"),
    ("recusa da troca sem registro", "create-search-gate.py", "        if why != UNREAD:", "        if False:", "replacesno"),
    ("só o primeiro nível", "create-search-gate.py", "        out += open_below(", "        [] and open_below(", "replacestree"),
    ("neta do kg não lida", "create-search-gate.py", 'read(key)["hierarchy"]["subtasks"] if below is None else below', "below or []", "replacestree"),
    ("hierarquia cortada aceita", "create-search-gate.py", '        if tree.get("truncated") or cuts', "        if cuts", "replacestree"),
    ("comentários cortados aceitos", "create-search-gate.py", 'or cuts.get("comments") or', "or", "replacestree"),
    ("hierarquia ausente aceita", "create-search-gate.py", '        tree, cuts = card.get("hierarchy"), ', '        tree, cuts = card.setdefault("hierarchy", {"subtasks": []}), ', "replacestree"),
    ("prioridade ausente aceita", "create-search-gate.py", ' or "priority" not in card:', ' or card.setdefault("priority", 0) is None:', "replacestree"),
    ("troca sem trava", "create-search-gate.py", "            fcntl.flock(REPLACE_LOCK, fcntl.LOCK_EX | fcntl.LOCK_NB)", "            pass", "replacesrace"),
    ("trava sem reler", "create-search-gate.py", "            lock_replaced(key)\n            card, key, why = replaced_problem(cn, bb, provider, kind, exe, ident)\n", "            lock_replaced(key)\n", "replaceslate"),
    ("outro dono calado", "create-search-gate.py", '    if owner not in ("-", bb.owner_of(title)):', "    if False:", "replacesowner"),
    ("aviso a quem não tem dono", "create-search-gate.py", '    if owner not in ("-", bb.owner_of(title)):', "    if True:", "replacesowner"),
    ("segurança trocada", "create-search-gate.py", "            if word:\n", "            if False:\n", "replacesno"),
    ("segurança do corpo trocada", "create-search-gate.py", 'security_term(what, c.get("description"))', "security_term(what)", "replacesno"),
    ("prioridade do ClickUp não lida", "create-search-gate.py", 'prio.get("id", prio.get("priority"))', 'prio.get("priority")', "replacestree"),
    ("mãe com filha aberta trocada", "create-search-gate.py", "        if kids:", "        if False:", "replacestree"),
    ("a própria mãe trocada", "create-search-gate.py", "    if ident == parent:", "    if False:", "replacesno"),
    ("trocado inexistente aceito", "create-search-gate.py", '        die(f"o card {ident} do --replaces não existe',
     '        return ident\n        die(f"o card {ident} do --replaces não existe', "replacesno"),
    ("fecha antes de criar", "create-search-gate.py", "        sys.exit(cn.create(provider, kind, exe, \"item.create\", args, plan, after))",
     "        after and after({\"identifier\": \"STUB-1\"})\n        sys.exit(cn.create(provider, kind, exe, \"item.create\", args, plan))", "replacesfail"),
    ("fechamento falho sai 0", "create-search-gate.py", "        return RC_NOT_CLOSED\n", "        return 0\n", "replacesfail"),
    ("resposta sem fechar aceita", "create-search-gate.py", "        if cn.facts(json.loads(r.stdout))[2] not in CLOSED_STATES:", "        if False:", "replacesfail"),
    ("sem reler antes de fechar", "create-search-gate.py", '            raise RuntimeError(f"ele {why}")', "            pass", "replacesfail"),
    ("verbo ausente descoberto tarde", "create-search-gate.py", "    if missing:\n", "    if False:\n", "replacesfail"),
    ("trocado lido fora do armazém local", "create-search-gate.py", 'cn.child(provider, kind, exe, ["item.read", ident])',
     'cn.child("none", kind, exe, ["item.read", ident])', "replaceslocal"),
    ("recusa sem registro", "create-search-gate.py", "    log_refusal(bb, title, origin, args)\n    print(json", "    print(json", "refusals"),
    ("registro aberto a todos", "backlog-balance.py", "    os.chmod(tmp, 0o600)", "    os.chmod(tmp, 0o644)", "refusals"),
    ("repetida conta de novo", "backlog-balance.py", "            out.setdefault(title, at)", "            out[(title, at)] = at", "refusals"),
    ("recusa velha conta", "backlog-balance.py", "        if lo < at <= hi:", "        if at <= hi:", "refusals"),
    ("registro que não se abre vira zero", "backlog-balance.py", "        raise Unmeasured(f\"o registro de recusas não se leu", "        return [], 0\n        raise Unmeasured(f\"o registro de recusas não se leu", "refusals"),
    ("linha torta calada", "backlog-balance.py", "sum(1 for r in rows if r is None)", "0", "refusals"),
    ("linha torta calada no daily", "backlog-balance.py", '    if res["refusals_torn"]:', "    if False:", "daily"),
    ("registro sem poda", "backlog-balance.py", "        if any(at and at < cutoff for at in ages):", "        if False:", "refusals"),
    ("fontes caladas no daily", "backlog-balance.py", "    out.append(f\"fontes (todos", "    str(f\"fontes (todos", "daily"),
    ("local não lido vira zero", "backlog-balance.py", '"local": None if local is None else n}', '"local": n}', "daily"),
    ("dia em UTC", "backlog-balance.py", "dt.timezone(dt.timedelta(hours=-3))", "dt.timezone.utc", "daily"),
    ("subtarefa conta no dia", "backlog-balance.py", '            if i.get("parent"):', "            if False:", "daily"),
    ("origem citada no texto", "backlog-balance.py", "or [NO_ORIGIN])[-1]", "or [NO_ORIGIN])[0]", "daily"),
    ("dia sem registro vira zero", "backlog-balance.py", "            if d >= day(refusals[0][0]):", "            if True:", "daily"),
    ("daily aceita truncada", "backlog-balance.py", "    compute(data, now, 1)   #", "    #", "daily"),
    ("daily sem a descrição", "backlog-balance.py", "local_file, description=True)", "local_file)", "dailylive"),
    ("daily sem o local", "backlog-balance.py", "    whole = data if local is None else merge_local(data, local)", "    whole = data", "dailylive"),
]


def main():
    fails, ok = [], 0

    def verdict(fn, *args):
        try:
            return fn(*args)
        except Exception as exc:  # noqa: BLE001 — o caso que estoura é vermelho (e o mutante que o estoura morde)
            return f"exceção {type(exc).__name__}: {exc}"

    # quatro por vez: em fila única a bancada passava do teto de 600 s da família (medido em 2026-12-26). Cada caso, cada
    # cópia limpa e cada mutante tem a própria árvore e o próprio mundo
    pool = concurrent.futures.ThreadPoolExecutor(max_workers=4)
    for (key, desc, _), msg in zip(CASES, pool.map(lambda c: verdict(c[2]), CASES)):
        if msg:
            fails.append(f"({key}) {desc}: {msg}")
        else:
            ok += 1
            print(f"ok   ({key}) {desc}")
    by_key = {k: fn for k, _, fn in CASES}
    targets = sorted({m[4] for m in MUTANTS})
    stub_cases = {"fails", "nosearch", "truncated", "capfail", "limitcut", "origin", "originbad", "brake", "brakescope",
                  "brakeok", "brakefail", "brakenolist", "wide", "widekey", "widesec", "security", "prio", "replaceslate", "replacesfail", "refusals", "daily"}
    clean_bad = [f"({k}) {msg}" for k, msg in zip(targets, pool.map(
        lambda k: verdict(by_key[k], build_tree(os.path.join(SCRATCH, f"clean-{k}"), stub=k in stub_cases)), targets)) if msg]
    kills = 0
    if clean_bad:
        fails.append("cópia limpa NÃO ficou verde no arranjo dos mutantes — nenhum mutante conta: " + "; ".join(clean_bad))
    else:
        def bite(mutant):
            """(morde?, motivo de não valer). Cada mutante tem a própria árvore e o próprio mundo."""
            name, fname, old, new, target = mutant
            mtm = build_tree(os.path.join(SCRATCH, "mut-" + name.replace(" ", "-").replace("/", "-")), stub=target in stub_cases)
            path = os.path.join(mtm, fname)
            with open(path, encoding="utf-8") as fh:
                src = fh.read()
            if src.count(old) != 1:
                return False, f"mutante «{name}»: a âncora não está no {fname} exatamente uma vez (a cura mudou?)"
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(old, new))
            msg = verdict(by_key[target], mtm)
            return bool(msg), "" if msg else f"mutante «{name}» NÃO morde: o caso ({target}) ficou verde"

        for mutant, (bit, why) in zip(MUTANTS, pool.map(bite, MUTANTS)):
            if bit:
                kills += 1
                print(f"ok   mutante «{mutant[0]}» morde ({mutant[4]})")
            else:
                fails.append(why)
    pool.shutdown()
    shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print(f"FALHA ({len(fails)}):")
        for f in fails:
            print(f"- {f}")
    state = "vermelha" if clean_bad else "verde"
    print(f"task-manager-create-search-bench: {ok}/{len(CASES)} caso(s) verdes; {kills}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {state}")
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
