#!/usr/bin/env python3
"""Bancada do «todo card tem nó» (SAC-1244): card-node.py, pelo tm.sh de verdade. LOCAL, sem rede.

Roda pela família run_task_manager_card_node_selftests do lint-selftest.sh. O provider `linear` é um executável FALSO com
estado num JSON (nunca o Linear real); o kg.py, o quota-fallback.py e o create-search-gate.py são os de verdade, e o cwd
é um repo git descartável com um grafo. Todo estado vai a um XDG_STATE_HOME temporário.
O que NÃO prova: a forma da resposta do Linear real (o item.list e o item.create têm a bancada deles) nem o ClickUp.

Três partes, no molde das bancadas do task manager: CASOS; CÓPIA LIMPA verde; MUTANTES, cada um reverte UMA cura e exige
que o caso dela reprove. Última linha com as contagens; rc 0 ou 1. `--only a,b` roda só esses casos, sem mutante.
"""
import json
import fcntl
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
import types
import time

import yaml

ARGS = sys.argv[1:]
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else None
ROOT = os.path.abspath(ARGS[0] if ARGS and not ARGS[0].startswith("--") else
                       subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip())
PULSE = "../baton-pulse.sh"
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
SCRATCH = tempfile.mkdtemp(prefix="tm-card-node-bench-")
GRAPH = """meta:
  id: tema
nodes:
  - id: Q_TEMA_ABERTO
    node_type: question
    status: open
    label: "Tema, cita SAC-2"
edges: []
"""
TEMA = "docs/graph/tema.kg.yaml#Q_TEMA_ABERTO"
SECRET = "Fulano Comercial Ltda"
FAKE = r'''import json, os, sys
P = os.environ["FAKE_DB"]
db = json.load(open(P)) if os.path.exists(P) else {"cards": {}, "mode": ""}
a = sys.argv[1:]
TYPES = {"Backlog": "backlog", "In Progress": "started", "Done": "completed", "Canceled": "canceled"}
def out(o): print(json.dumps(o)); sys.exit(0)
def bye(msg, rc=1): print(msg, file=sys.stderr); sys.exit(rc)
def view(k):
    c = db["cards"][k]
    return {"identifier": k, "title": c["title"], "url": "https://app.example/" + k, "description": c.get("description"),
            "state": {"name": c["state"], "type": TYPES[c["state"]]}}
if a == ["--capabilities"]:
    print("item.create\nitem.read\nitem.list\nsearch.query\nstatus.transition\nhierarchy.subtask_create"); sys.exit(0)
v, r = a[0], a[1:]
if v == "search.query": out({"query": r[0], "count": 0, "issues": []})
if v in ("item.create", "hierarchy.subtask_create"):
    if "--node" in r: bye("opção desconhecida: --node", 2)
    if db["mode"] == "quota":
        print(json.dumps({"ok": False, "reason": "quota"})); bye("usage limit exceeded")
    k = "../../evil" if db["mode"] == "evil" else "SAC-%d" % (len(db["cards"]) + 1)
    flags = r[1:] if v != "item.create" else r
    o = dict(zip(flags[::2], flags[1::2]))
    db["cards"][k] = {"title": o["--title"], "description": o.get("--description"), "state": "Backlog"}
    json.dump(db, open(P, "w")); out(view(k))
if v == "item.read": out(view(r[0])) if r[0] in db["cards"] else bye("não achado")
if v == "status.transition":
    if r[1] not in TYPES: bye("estado desconhecido")
    db["cards"][r[0]]["state"] = r[1]; json.dump(db, open(P, "w")); out(view(r[0]))
if v == "item.list":
    if db["mode"] == "listfail": bye("rede fora")
    want = r[r.index("--state-type") + 1].split(",")
    rows = [view(k) for k in db["cards"] if view(k)["state"]["type"] in want]
    out({"count": len(rows), "truncated": db["mode"] == "truncated", "issues": rows})
if v == "link.create" and db["cards"].keys() >= {"SAC-1"} and "--type" in r and r[3] != "relates":
    if r[1] not in db["cards"]: bye("não achado")
    out({"from": r[0], "to": r[1], "type": r[3], "created": True})
if v == "comment.list": out({"comments": []})
bye("verbo fora", 2)
'''


def build_tree(dst, vendor=True):
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "quota-fallback.py", "card-node.py", "work_now.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    shutil.copy2(os.path.join(TM_DIR, "adapters", "kg.py"), os.path.join(tm, "adapters", "kg.py"))
    os.makedirs(os.path.join(dst, ".claude", "utils", "kg"))
    shutil.copy2(os.path.join(ROOT, ".claude", "utils", "kg", "yaml_text.py"), os.path.join(dst, ".claude", "utils", "kg"))
    shutil.copy2(os.path.join(ROOT, ".claude", "validation", "baton-pulse.sh"), os.path.join(tm, PULSE))
    shutil.copy2(os.path.join(ROOT, ".claude", "validation", "task-manager-clickup-bench.py"), os.path.join(tm, "../clickup-bench.py"))
    with open(os.path.join(tm, "adapters", "linear.py"), "w", encoding="utf-8") as fh:
        fh.write(FAKE)
    if vendor:
        os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
        for n in ("tools", "spec"):
            os.symlink(os.path.join(ROOT, "vendor", "kg-ssot", n), os.path.join(dst, "vendor", "kg-ssot", n))
    os.symlink(os.path.join(ROOT, ".claude", "validation"), os.path.join(dst, ".claude", "validation"))
    return tm


class World:
    def __init__(self, tm=None, provider="linear", vendor=True):
        self.base = tempfile.mkdtemp(dir=SCRATCH)
        self.tm = tm or build_tree(os.path.join(self.base, "tree"), vendor)
        self.provider, self.db = provider, os.path.join(self.base, "db.json")
        self.nodes = os.path.join(self.base, "card-nodes")
        self.repo = os.path.join(self.base, "repo")
        os.makedirs(os.path.join(self.repo, "docs", "graph"))
        with open(os.path.join(self.repo, "docs", "graph", "tema.kg.yaml"), "w", encoding="utf-8") as fh:
            fh.write(GRAPH)
        for a in (["init", "-q"], ["add", "."], ["-c", "user.email=b@l", "-c", "user.name=b", "commit", "-qm", "g"]):
            subprocess.run(["git", "-C", self.repo, *a], capture_output=True, check=True)

    def data(self):
        if not os.path.exists(self.db):
            return {"cards": {}, "mode": ""}
        with open(self.db, encoding="utf-8") as fh:
            return json.load(fh)

    def mode(self, m):
        self.put(mode=m)

    def put(self, mode=None, **cards):
        """Muda o provider por fora do tm.sh: put(SAC_3="In Progress") cria ou troca o estado do SAC-3."""
        db = self.data()
        db["mode"] = db["mode"] if mode is None else mode
        for k, state in cards.items():
            db["cards"].setdefault(k.replace("_", "-"), {"title": "por fora"})["state"] = state
        with open(self.db, "w", encoding="utf-8") as fh:
            json.dump(db, fh)

    def exec(self, cmd, cwd=None, drop=(), env=None):
        p = subprocess.run(cmd, capture_output=True, text=True, env=self.environ(env, drop), timeout=120, cwd=cwd or self.repo)
        try:
            out = json.loads(p.stdout)
        except ValueError:
            out = p.stdout.strip()
        return p.returncode, out, p.stderr.strip()

    def environ(self, more=None, drop=()):
        env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS", "ONION_"))}
        env.update({"TASK_MANAGER_PROVIDER": self.provider, "TM_ENV_FILE": os.path.join(self.base, "nao-existe.env"),
                    "LC_ALL": "C.UTF-8", "XDG_STATE_HOME": os.path.join(self.base, "state"), "FAKE_DB": self.db,
                    "TM_CARD_NODES_ROOT": self.nodes, "KG_TASKS_ROOT": os.path.join(self.base, "kgstore"),
                    "TM_LOCAL_ROOT": os.path.join(self.base, "local"), **(more or {})})
        for k in drop:
            env.pop(k, None)
        return env

    def run(self, *args, env=None):
        if args[:1] == ("item.create",) and "--origin" not in args:
            args = (*args, "--origin", "pedido")   # a origem é obrigatória (SAC-1295); esta bancada mede outra coisa e declara «pedido»
        return self.exec(["bash", os.path.join(self.tm, "tm.sh"), *args], env=env)

    def cn(self, *args):
        return self.exec(["python3", "-I", "-B", os.path.join(self.tm, "card-node.py"), *args])

    def new(self, title="Zebra xilofone", *extra):
        return self.run("item.create", "--title", title, "--related", "SAC-900", *extra)

    def file(self, key):
        return os.path.join(self.nodes, "store", key.lower(), "card.kg.yaml")

    def graph(self, key, root=None):
        path = os.path.join(root, "cards", key.lower() + ".kg.yaml") if root else self.file(key)
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8") as fh:
            return yaml.safe_load(fh)

    def node(self, key, root=None):
        g = self.graph(key, root)
        return g and next(n for n in g["nodes"] if n["id"] == key.replace("-", "_"))

    def edges(self, key, root=None):
        g = self.graph(key, root) or {"nodes": [], "edges": []}
        ref = {n["id"]: n["x_ref"] for n in g["nodes"] if "x_ref" in n}
        return sorted((e["edge_type"], e.get("label"), ref[e["to"]]) for e in g["edges"] if e["to"] in ref)


# ── casos ────────────────────────────────────────────────────────────────────
def c_node_flag(tm=None):
    w = World(tm)
    rc, out, err = w.new("Zebra xilofone", "--node", TEMA)
    n = w.node("SAC-1")
    if rc != 0 or not n or (n["status"], n["node_type"], n["trace"], n["label"]) != (
            "open", "artifact", "https://app.example/SAC-1", "Zebra xilofone"):
        return f"rc {rc}, nó {n} ({err[:200]})"
    if w.edges("SAC-1") != [("TRACES_TO", "nasce de", TEMA), ("TRACES_TO", "relacionado", "SAC-900")]:
        return f"arestas {w.edges('SAC-1')}"
    if f"Nó no grafo: {TEMA}" not in w.data()["cards"]["SAC-1"]["description"] or out["node"]["edges"] != 2:
        return f"o corpo não cita o nó, ou a saída não o conta: {out}"
    dirty = subprocess.run(["git", "-C", w.repo, "status", "--porcelain"], capture_output=True).stdout
    w.cn("measure", "--record")
    loose = [p for d, ds, fs in os.walk(w.nodes) for p in [d, *(os.path.join(d, f) for f in fs)] if os.stat(p).st_mode & 0o77]
    if loose or dirty:
        return f"pasta tem de ser 700 e arquivo 600 ({loose[:3]}), ou a criação sujou o repo ({dirty})"
    return ""


def c_short_name(tm=None):
    w = World(tm)
    rc, _, err = w.new("Zebra xilofone", "--node", "tema#Q_TEMA_ABERTO")
    if rc != 0 or ("TRACES_TO", "nasce de", TEMA) not in w.edges("SAC-1"):
        return f"o nome curto que a busca mostra não resolveu: rc {rc}, {w.edges('SAC-1')} ({err[:200]})"
    return ""


def c_node_missing(tm=None):
    w = World(tm)
    w.run("item.create", "--title", "Zebra xilofone")          # grava o recibo da busca
    for ref, want in ((TEMA + "_NAO", 1), ("docs/graph/outro.kg.yaml#Q", 1), ("sem-id", 2)):
        rc, _, err = w.run("item.create", "--title", "Zebra xilofone", "--no-match", "zebra", "--node", ref)
        if rc != want or w.data()["cards"] or "nada foi criado" not in err:
            return f"--node {ref}: rc {rc} (esperado {want}), cards {w.data()['cards']} ({err[:200]})"
    receipts = os.listdir(os.path.join(w.base, "state", "onion", "tm-create-search"))
    return "" if len(receipts) == 1 else "o nó recusado gastou o recibo da busca"


def c_store_closed(tm=None):
    w = World(tm)
    with open(w.nodes, "w", encoding="utf-8") as fh:
        fh.write("x")
    rc, _, err = w.new()
    if rc != 1 or w.data()["cards"] or "Cura" not in err:
        return f"armazém que não abre tem de sair rc 1 sem criar: rc {rc}, {w.data()['cards']} ({err[:200]})"
    return ""


def c_evil_id(tm=None):
    """O provider devolve o id `../../evil`: o card nasce, o nó não, e nada se grava fora do armazém. O CARD_RE do create
    é a única barreira contra o caminho que sobe de pasta."""
    w = World(tm)
    w.mode("evil")
    rc, out, err = w.new("Zebra maligna")
    store = os.path.realpath(os.path.join(w.nodes, "store"))
    outside = [os.path.join(d, f) for d, _, fs in os.walk(w.base) for f in fs
               if f == "card.kg.yaml" and not os.path.realpath(os.path.join(d, f)).startswith(store + os.sep)]
    node = out.get("node", {}) if isinstance(out, dict) else {}
    if rc != 0 or out.get("identifier") != "../../evil" or "error" not in node or outside \
            or os.path.exists(os.path.join(w.base, "evil")):
        return f"id que sobe de pasta: rc {rc}, nó {node}, fora do armazém {outside} ({err[:200]})"
    return ""


def c_node_fails_after(tm=None):
    w = World(tm)
    w.new()
    with open(os.path.join(w.nodes, "store", "sac-2"), "w", encoding="utf-8") as fh:
        fh.write("x")
    rc, out, err = w.new("Outra coisa")
    if rc != 0 or out.get("identifier") != "SAC-2" or "error" not in out["node"] or "FOI criado" not in err \
            or "ensure SAC-2" not in err:
        return f"nó que falha depois do card: rc {rc}, {out} ({err[:200]})"
    return ""


def c_no_vendor(tm=None):
    w = World(tm, vendor=False)
    rc, out, err = w.new("Zebra xilofone", "--node", TEMA)
    if rc != 0 or "SAC-1" not in w.data()["cards"] or "lacuna" not in err or "error" not in out["node"]:
        return f"sem a kg-ssot a criação segue com a lacuna: rc {rc}, {out} ({err[:200]})"
    rc, _, err = w.cn("measure")
    return "" if rc == 2 and "NÃO MEDI" in err else f"sem a kg-ssot a medição é NÃO MEDI: rc {rc}"


def c_unresolved(tm=None):
    w = World(tm)
    rc, out, err = w.run("item.create", "--title", "Zebra", "--related", "fantasma#NO_X")
    if rc != 0 or out["node"]["edges"] != 0 or "não achada" not in err:
        return f"relacionado que não existe não conta como aresta para fora: rc {rc}, {out} ({err[:200]})"
    return ""


def c_quota(tm=None):
    w = World(tm)
    w.new("Semente")
    w.mode("quota")
    store = os.path.join(w.base, "local", "store")
    rc, _, err = w.new("Local um", "--node", TEMA)
    rc2, _, err2 = w.run("item.create", "--title", "Local dois", "--related", "KG-1")
    if rc or rc2 or ("TRACES_TO", "nasce de", TEMA) not in w.edges("KG-1", store) or w.graph("KG-1"):
        return (f"na cota as arestas entram no grafo do card local, sem 2º nó: rc {rc}/{rc2}, "
                f"{w.edges('KG-1', store)} ({err[-200:]} {err2[-200:]})")
    w.mode("")
    rc, _, err = w.run("sync")
    # o provider falso não tem o verbo link.create: a relação estruturada é recusada, vai para links_failed e o sync sai
    # rc 1 (KG-63); o nó e as arestas sobem do mesmo jeito
    if rc != 1 or "link.create" not in err or ("TRACES_TO", "nasce de", TEMA) not in w.edges("SAC-2") \
            or w.edges("SAC-3") != [("TRACES_TO", "relacionado", "SAC-2")]:
        return f"o sync não levou o nó ao id remoto: rc {rc}, {w.edges('SAC-2')} {w.edges('SAC-3')} ({err[:300]})"
    return ""


def c_subtask(tm=None):
    w = World(tm)
    w.new()
    rc, _, err = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha", "--node", TEMA)
    if rc != 0 or w.edges("SAC-2") != [("TRACES_TO", "fatia de", "SAC-1"), ("TRACES_TO", "nasce de", TEMA)]:
        return f"subtarefa: rc {rc}, {w.edges('SAC-2')} ({err[:200]})"
    return ""


def c_close(tm=None):
    w = World(tm)
    w.new()
    for state, want in (("Done", "done"), ("In Progress", "open"), ("Canceled", "superseded")):
        rc, out, err = w.run("status.transition", "SAC-1", state)
        if rc != 0 or out["state"]["name"] != state or w.node("SAC-1")["status"] != want:
            return f"{state}: rc {rc}, nó {w.node('SAC-1')['status']}, esperado {want} ({err[:200]})"
    rc, _, _ = w.run("status.transition", "SAC-1", "Inexistente")
    return "" if rc == 1 and w.node("SAC-1")["status"] == "superseded" else f"transição recusada: rc {rc}"


SID = "sessao-da-bancada-1"


def now_of(w, sid=SID):
    """[(ref, repo, via)] do registro da sessão, conferindo a forma e as permissões; None sem registro."""
    p = os.path.join(w.base, "state", "onion", "work-now", sid + ".json")
    if not os.path.exists(p):
        return None
    with open(p, encoding="utf-8") as fh:
        d = json.load(fh)
    loose = [x for x in (p, os.path.dirname(p)) if os.stat(x).st_mode & 0o77]
    if loose or (d["schema"], d["session"], d["repo"]) != ("onion.work-now/v1", sid, "repo") or \
            any(set(c) != {"ref", "repo", "since", "renewed_at", "via"} for c in d["cards"]):
        return f"registro fora da forma: {d} {loose}"
    return [(c["ref"], c["repo"], c["via"]) for c in d["cards"]]


def c_declare(tm=None):
    """status.transition: em andamento declara; fila, concluído e cancelado tiram; sem sessão nada se grava."""
    w = World(tm)
    w.new()
    w.new("Outro")
    env = {"CLAUDE_CODE_SESSION_ID": SID}
    for state in ("Done", "Canceled", "Backlog"):
        w.run("status.transition", "SAC-1", "In Progress", env=env)
        w.run("status.transition", "SAC-2", "In Progress", env=env)
        if now_of(w) != [("SAC-1", "repo", "status.transition"), ("SAC-2", "repo", "status.transition")]:
            return f"pôr em andamento não declarou os dois: {now_of(w)}"
        w.run("status.transition", "SAC-1", state, env=env)
        if now_of(w) != [("SAC-2", "repo", "status.transition")]:
            return f"{state} não tirou só o SAC-1: {now_of(w)}"
        w.run("status.transition", "SAC-2", state, env=env)
        if now_of(w) is not None:
            return f"sem card, o registro devia sumir: {now_of(w)}"
    w.run("status.transition", "SAC-1", "Inexistente", env=env)
    w.run("status.transition", "SAC-1", "In Progress", env={"CLAUDE_CODE_SESSION_ID": ""})
    return "" if now_of(w) is None else "gravou sem sessão ou sem transição"


def c_declare_fails(tm=None):
    """A declaração que falha não muda o rc nem a saída do status.transition, e avisa em uma linha."""
    w = World(tm)
    w.new()
    want = w.run("status.transition", "SAC-1", "In Progress", env={"CLAUDE_CODE_SESSION_ID": ""})
    os.makedirs(os.path.join(w.base, "state", "onion"), exist_ok=True)
    with open(os.path.join(w.base, "state", "onion", "work-now"), "w", encoding="utf-8") as fh:
        fh.write("x")
    rc, out, err = w.run("status.transition", "SAC-1", "In Progress", env={"CLAUDE_CODE_SESSION_ID": SID})
    if (rc, out) != want[:2] or rc != 0:
        return f"a falha mudou o rc ou a saída: {rc} {out}"
    return "" if "não gravei que SAC-1" in err and len(err.splitlines()) == 1 else f"aviso esperado em uma linha: {err[:300]}"


def module(w, name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(w.tm, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def c_declare_fifo(tm=None):
    """Registro que é FIFO, com e sem quem escreva, ou link: o status.transition sai igual, sem prender."""
    w = World(tm)
    w.new()
    cmd = ["timeout", "20", "bash", os.path.join(w.tm, "tm.sh"), "status.transition", "SAC-1", "In Progress"]
    want = w.exec(cmd, env={"CLAUDE_CODE_SESSION_ID": ""})
    w.exec(cmd, env={"CLAUDE_CODE_SESSION_ID": SID})
    path = os.path.join(w.base, "state", "onion", "work-now", SID + ".json")
    with open(path, "rb") as fh:
        good = fh.read()
    os.rename(path, path + ".bom")
    os.symlink(path + ".bom", path)
    got = [w.exec(cmd, env={"CLAUDE_CODE_SESSION_ID": SID})]
    linked = os.path.islink(path)
    os.unlink(path)
    os.mkfifo(path)
    got.append(w.exec(cmd, env={"CLAUDE_CODE_SESSION_ID": SID}))
    fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)
    try:
        os.write(fd, good)
        got.append(w.exec(cmd, env={"CLAUDE_CODE_SESSION_ID": SID}))
    finally:
        os.close(fd)
    if want[0] != 0 or any(g[:2] != want[:2] for g in got):
        return f"o registro que não é arquivo mudou o rc ou a saída: {[(g[0], g[1] == want[1]) for g in got]}"
    if not linked or os.path.isfile(path) or any("não gravei que SAC-1" not in g[2] for g in got):
        return f"o que não é arquivo comum foi aceito ou trocado: {[g[2][:120] for g in got]}"
    return ""


def c_declare_pipe(tm=None):
    """Quem lia a saída fechou o pipe: o card já mudou, então declara e tira do mesmo jeito, com o rc 120 de sempre."""
    w = World(tm)
    w.new()

    def closed(state, sid):
        r, out = os.pipe()
        os.close(r)
        try:
            return subprocess.run(["bash", os.path.join(w.tm, "tm.sh"), "status.transition", "SAC-1", state], cwd=w.repo, stdout=out,
                                  stderr=subprocess.DEVNULL, env=w.environ({"CLAUDE_CODE_SESSION_ID": sid}), timeout=60).returncode
        finally:
            os.close(out)
    got = [closed("In Progress", ""), closed("In Progress", SID), now_of(w), closed("Done", SID), now_of(w)]
    return "" if got == [120, 120, [("SAC-1", "repo", "status.transition")], 120, None] else f"pipe fechado: {got}"


def c_declare_wait(tm=None):
    """A trava presa por outro: a resposta sai antes da espera, e o teto de 1 s vale para as duas escritas e para o sync inteiro."""
    w = World(tm)
    w.new()
    w.run("status.transition", "SAC-1", "In Progress", env={"CLAUDE_CODE_SESSION_ID": SID})
    lock = os.open(os.path.join(w.base, "state", "onion", "work-now", ".lock"), os.O_RDWR)
    fcntl.flock(lock, fcntl.LOCK_EX)
    try:
        p = subprocess.Popen(["bash", os.path.join(w.tm, "tm.sh"), "status.transition", "SAC-1", "In Progress"], cwd=w.repo,
                             env=w.environ({"CLAUDE_CODE_SESSION_ID": SID}), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        p.stdout.read1(1 << 16)
        t0 = time.monotonic()
        p.stdout.read()
        gap, rc = time.monotonic() - t0, p.wait()
    finally:
        os.close(lock)
    if rc != 0 or not 0.7 <= gap < 2.5:
        return f"da resposta ao fim passaram {gap:.2f} s (espera-se perto de 1), rc {rc}"
    cn, seen = module(w, "card-node"), []

    class Work:
        def declare(self, session, ref, via, until=None):
            seen.append(until)

        def clear(self, session, ref, until=None):
            seen.append(until)
    cn.sibling, old = lambda path: Work(), os.environ.get("CLAUDE_CODE_SESSION_ID")
    os.environ["CLAUDE_CODE_SESSION_ID"], t0 = SID, time.monotonic()
    try:
        cn.declare_now("SAC-1", "started", "KG-1")
        cn.declare_now("SAC-1", "completed", "KG-1")
    finally:
        os.environ.pop("CLAUDE_CODE_SESSION_ID") if old is None else os.environ.update(CLAUDE_CODE_SESSION_ID=old)
    if len(seen) != 4 or None in seen or seen[0] != seen[1] or seen[2] != seen[3] or seen[3] > t0 + 1.5:
        return f"as duas escritas não dividem um teto de 1 s: {[s and round(s - t0, 2) for s in seen]}"
    qf, waits, clock = module(w, "quota-fallback"), [], [0.0]

    def spend(cmd, **kw):
        if "rename" in cmd:
            waits.append(float(cmd[cmd.index("--wait") + 1]) if "--wait" in cmd else 3.0)
            clock[0] += 0.6
        return subprocess.CompletedProcess(cmd, 0, "", "")
    qf.subprocess, qf.time = types.SimpleNamespace(run=spend, DEVNULL=-3), types.SimpleNamespace(monotonic=lambda: clock[0])
    for n in (1, 2, 3):
        qf.adopt_node(f"SAC-{n}", f"KG-{n}")
    return "" if waits == [1.0, 0.4, 0.0] else f"o sync não soma a espera entre os cards: {waits}"


def c_declare_sync(tm=None):
    """O card local que sobe leva a declaração para o id remoto."""
    w = World(tm)
    w.new("Semente")
    w.mode("quota")
    w.new("Local um")
    w.run("status.transition", "KG-1", "In Progress", env={"CLAUDE_CODE_SESSION_ID": SID})
    before = now_of(w)
    w.mode("")
    w.run("sync")
    want = [("KG-1", "repo", "status.transition")], [("SAC-2", "repo", "status.transition")]
    return "" if (before, now_of(w)) == want else f"{before} -> {now_of(w)}"


def c_depends(tm=None):
    """link.create: a dependência vira DEPENDS_ON no nó de quem depende, pelos dois tipos; sem nó, avisa com a cura; saída crua."""
    w = World(tm)
    for t in ("A", "B", "C"):
        w.new(t)
    dep = ("DEPENDS_ON", "depende-de")
    rc, out, err = w.run("link.create", "SAC-1", "SAC-2", "--type", "blocked_by")
    if rc or out != {"from": "SAC-1", "to": "SAC-2", "type": "blocked_by", "created": True} or (*dep, "SAC-2") not in w.edges("SAC-1"):
        return f"blocked_by não gravou a aresta: rc {rc} {out} {w.edges('SAC-1')} ({err[:200]})"
    w.run("link.create", "SAC-1", "SAC-3", "--type", "blocks")
    w.run("link.create", "SAC-1", "SAC-3", "--type", "blocks")
    w.run("link.create", "SAC-2", "SAC-3", "--type", "relates")
    got = [[e for e in w.edges(k) if e[0] == "DEPENDS_ON"] for k in ("SAC-1", "SAC-2", "SAC-3")]
    if got != [[(*dep, "SAC-2")], [], [(*dep, "SAC-1")]]:
        return f"a aresta foi ao nó errado, repetiu, ou nasceu de um relates: {got}"
    w.put(SAC_8="Backlog")
    rc, _, err = w.run("link.create", "SAC-8", "SAC-1", "--type", "blocked_by")
    if rc != 0 or "ensure SAC-8" not in err or w.graph("SAC-8"):
        return f"card sem nó: rc {rc} ({err[:200]})"
    rc, _, err = w.run("link.create", "SAC-1", "SAC-77", "--type", "blocked_by")
    if rc != 1 or (*dep, "SAC-77") in w.edges("SAC-1"):
        return f"relação recusada pelo provider não pode deixar aresta: rc {rc}"
    k = World(tm, provider="kg")
    k.new("A")
    k.new("B")
    rc, _, err = k.run("link.create", "KG-1", "KG-2", "--type", "blocked_by")
    a, b = (k.run("item.read", x)[1]["dependencies"] for x in ("KG-1", "KG-2"))
    k.new("C")
    none = k.run("item.read", "KG-3")[1]["dependencies"]
    with open(os.path.join(k.base, "kgstore", "cards", "kg-2.kg.yaml"), "w", encoding="utf-8") as fh:
        fh.write("{torto")
    gap = k.run("item.read", "KG-3")[1]["dependencies"]["recorded"]
    if gap is not None or k.run("item.read", "KG-1")[1]["dependencies"]["recorded"] is not True:
        return f"card ilegível no armazém: recorded devia ser null onde nada se achou: {gap}"
    if rc or (*dep, "KG-2") not in k.edges("KG-1", os.path.join(k.base, "kgstore")) or \
            a != {"depends_on": ["KG-2"], "needed_by": [], "recorded": True} or \
            b != {"depends_on": [], "needed_by": ["KG-1"], "recorded": True} or \
            none != {"depends_on": [], "needed_by": [], "recorded": False}:
        return f"provider kg: rc {rc} {a} {b} {none} ({err[:200]})"
    return ""


def c_work_now(tm=None):
    """work_now.py à mão: refs e sessão estritas, renovação sem mexer no since, KG por repo, registro torto preservado."""
    w = World(tm)

    def wn(*a, sid=SID, cwd=None):
        return w.exec(["python3", "-I", "-B", os.path.join(w.tm, "work_now.py"), *a], cwd=cwd, env={"CLAUDE_CODE_SESSION_ID": sid})
    for ref in ("sac-1", "SAC-0", "SAC-1\n", "SAC-1 ", "../SAC-1", "KG-VPS-1", "KG-v-1", "SAC", "86adfe9eb", ""):
        if wn("set", ref)[0] != 2 or now_of(w) is not None:
            return f"ref aceita: {ref!r}"
    for sid in ("", "curto", "../../../fora-da-pasta", "a/b/c/d/e/f"):
        if wn("set", "SAC-1", sid=sid)[0] != 2:
            return f"sessão aceita: {sid!r}"
    for ref in ("SAC-1", "KG-7", "KG-vps-7"):
        if wn("set", ref)[0] != 0:
            return f"ref recusada: {ref}"
    path = os.path.join(w.base, "state", "onion", "work-now", SID + ".json")
    with open(path, encoding="utf-8") as fh:
        old = fh.read()
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(re.sub(r"20[0-9]{2}-", "2001-", old))
    wn("set", "SAC-1")
    with open(path, encoding="utf-8") as fh:
        c = json.load(fh)["cards"][0]
    if c["since"][:4] != "2001" or c["renewed_at"][:4] == "2001":
        return f"renovar mudou o since, ou não renovou: {c}"
    other = os.path.join(w.base, "outro")
    os.makedirs(other)
    wn("set", "KG-7", cwd=other)
    wn("clear", "KG-7")
    rows = [(x["ref"], x["repo"]) for x in wn("list", "--json")[1]["sessions"][0]["cards"]]
    if rows != [("SAC-1", "repo"), ("KG-vps-7", "repo"), ("KG-7", "outro")]:
        return f"o KG de um repo não é o do outro: {rows}"
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("{torto")
    rc = wn("set", "SAC-2")[0]
    with open(path, encoding="utf-8") as fh:
        kept = fh.read()
    if rc != 1 or kept != "{torto":
        return "registro ilegível tem de recusar, sem apagar o que estava lá"
    late = "a-ultima-sessao"      # na ordem dos nomes, o registro torto do SID vem depois; o da outra ponta também tem de trocar
    last = "z-ultima-sessao"
    wn("set", "KG-9", sid=late), wn("set", "KG-9", sid=last)
    rc, _, err = wn("rename", "KG-9", "SAC-9")
    if rc != 1 or SID not in err or [now_of(w, s) for s in (late, last)] != [[("SAC-9", "repo", "manual")]] * 2:
        return f"o registro torto de uma sessão parou a troca das outras: rc {rc} {now_of(w, late)} {now_of(w, last)} ({err[:200]})"
    if [wn("set", "SAC-1", "--wait", x)[0] for x in ("4", "-1", "x")] != [2, 2, 2]:
        return "--wait fora de 0 a 3 foi aceito"
    wn("clear", "--all", sid=late), wn("clear", "--all", sid=last)
    if wn("clear", "--all")[0] != 0 or sorted(os.listdir(os.path.dirname(path))) != [".lock"]:
        return "clear --all não limpou, ou sobrou temporário"
    return ""


def c_provider_kg(tm=None):
    w = World(tm, provider="kg")
    store = os.path.join(w.base, "kgstore")
    rc, _, err = w.new("Zebra", "--node", TEMA)
    if rc != 0 or ("TRACES_TO", "nasce de", TEMA) not in w.edges("KG-1", store) or os.path.exists(w.nodes):
        return f"provider kg: rc {rc}, {w.edges('KG-1', store)} ({err[:200]})"
    w.run("status.transition", "KG-1", "Done")
    return "" if w.node("KG-1", store)["status"] == "done" else "o card local fechado não fechou o nó"


def seed(w):
    """SAC-1 com nó e aresta; SAC-2 só citado no repo; SAC-3 sem nada; SAC-4 fechado por fora, com nó aberto."""
    w.new("Um")
    w.put(SAC_2="Backlog", SAC_3="In Progress")
    w.new("Quatro")
    w.put(SAC_4="Done")


def c_measure(tm=None):
    w = World(tm)
    seed(w)
    rc, m, err = w.cn("measure", "--json")
    want = {"open": 3, "with_node": 2, "own_node": 1, "cited": 1, "without_node": 1, "own_with_outward_edge": 1,
            "diverged": 1}
    got = {k: m[k] for k in want} if rc == 0 else None
    if got != want or m["without_cards"] != ["SAC-3"] or m["diverged_cards"][0]["card"] != "SAC-4":
        return f"rc {rc}, {got} ({err[:200]})"
    return "" if not os.path.exists(os.path.join(w.nodes, "ratchet.json")) else "sem --record a medição gravou a catraca"


def c_worktree(tm=None):
    """Numa worktree sem o arquivo de ambiente, o medidor acha o provider onde o tm.sh acha (a árvore principal) e conta
    o card local; antes, o provider vinha «worktree-sem-env» e o card local sumia da conta, calado."""
    w = World(tm)
    w.new("Um")
    w.mode("quota")
    w.new("Local")
    w.mode("")
    wt, envf = os.path.join(w.base, "wt"), os.path.join(w.repo, ".env")
    subprocess.run(["git", "-C", w.repo, "worktree", "add", "-q", "--detach", wt], capture_output=True, check=True)
    with open(envf, "w", encoding="utf-8") as fh:
        fh.write("TASK_MANAGER_PROVIDER=linear\n")
    cmd = ["python3", "-I", "-B", os.path.join(w.tm, "card-node.py"), "measure", "--json"]
    rc, m, err = w.exec(cmd, cwd=wt, drop=("TASK_MANAGER_PROVIDER", "TM_ENV_FILE"))
    got = {k: m.get(k) for k in ("open", "own_node")} if isinstance(m, dict) else m
    if rc != 0 or got != {"open": 2, "own_node": 2}:
        return f"a worktree contou sem o card local: rc {rc}, {got} ({err[:200]})"
    os.remove(envf)
    rc, out, err = w.exec(cmd, cwd=wt, drop=("TASK_MANAGER_PROVIDER", "TM_ENV_FILE"))
    return "" if rc == 2 and "NÃO MEDI" in err else f"sem provider a medição saiu rc {rc}: {str(out)[:120]} ({err[:200]})"


def c_not_measured(tm=None):
    w = World(tm)
    seed(w)
    for m in ("listfail", "truncated"):
        w.mode(m)
        rc, out, err = w.cn("measure", "--record")
        if rc != 2 or "NÃO MEDI" not in err or out:
            return f"{m}: rc {rc}, saída {out!r} ({err[:200]})"
    w.mode("")
    with open(w.file("SAC-1"), "w", encoding="utf-8") as fh:
        fh.write("nodes: [")
    rc, out, err = w.cn("measure")
    if rc != 2 or "NÃO MEDI" not in err:
        return f"grafo ilegível: rc {rc}, {out!r} ({err[:200]})"
    with open(w.file("SAC-1"), "w", encoding="utf-8") as fh:
        fh.write("nodes: [ # zebra")
    rc, _, err = w.run("item.create", "--title", "Zebra")
    return "" if rc == 2 and "LACUNA" in err else f"a busca calou o nó ilegível: rc {rc} ({err[:200]})"


def c_ratchet(tm=None):
    w = World(tm)
    seed(w)
    _, a, err = w.cn("measure", "--record")
    w.cn("ensure", "SAC-3", "--node", TEMA)
    _, b, _ = w.cn("measure", "--record")
    w.put(SAC_9="Backlog")
    _, c, _ = w.cn("measure", "--record")
    _, d, _ = w.cn("measure", "--record")
    if "1ª medição" not in a or "catraca ok (piso 1)" not in b or "CATRACA SUBIU: 1 sem nó, piso 0" not in c or "SUBIU" not in d:
        return f"catraca: {a!r} | {b!r} | {c!r} | {d!r} ({err[:200]})"
    with open(os.path.join(w.nodes, "history.tsv"), encoding="utf-8") as fh:
        return "" if len(fh.readlines()) == 5 else "o histórico não tem cabeçalho e 4 medições"


def c_reconcile(tm=None):
    w = World(tm)
    seed(w)
    rc, out, _ = w.cn("reconcile")
    if rc != 0 or out["nodes"] != [{"card": "SAC-4", "from": "open", "to": "done"}] or w.node("SAC-4")["status"] != "open":
        return f"o dry-run lista e não grava: rc {rc}, {out}"
    rc, _, err = w.cn("reconcile", "--apply")
    _, m, _ = w.cn("measure", "--json")
    return "" if rc == 0 and w.node("SAC-4")["status"] == "done" and m["diverged"] == 0 else f"rc {rc}, {m} ({err[:200]})"


def c_ensure(tm=None):
    w = World(tm)
    seed(w)
    w.cn("ensure", "SAC-3", "--node", TEMA)
    rc, _, err = w.cn("ensure", "SAC-3", "--related", "SAC-1")
    rc2, _, _ = w.cn("ensure", "SAC-3", "--related", "SAC-1,SAC-5")
    want = [("TRACES_TO", "nasce de", TEMA), ("TRACES_TO", "relacionado", "SAC-1"), ("TRACES_TO", "relacionado", "SAC-5")]
    if rc or rc2 or w.edges("SAC-3") != want:
        return f"ensure soma arestas sem repetir: rc {rc}/{rc2}, {w.edges('SAC-3')} ({err[:200]})"
    return ""


def c_import(tm=None):
    w = World(tm)
    tsv = os.path.join(w.base, "triage.tsv")
    rows = [["# card", "estado", "motivo", "no_status", "arestas", "conferir", "titulo"],
            ["SAC-11", "backlog", SECRET, "CRIAR claim@algum-grafo", "mae-de SAC-12..13,15; depende-de SAC-14(done)", "SIM", SECRET],
            ["SAC-12", "started", SECRET, "EXISTE docs/graph/tema.kg.yaml (Q_TEMA...)", "fatia-de SAC-11; responde-a sinal-x",
             "nao", SECRET],
            [SECRET, "backlog", "", "", "", "", ""], ["SAC-13", "curta"]]
    with open(tsv, "w", encoding="utf-8") as fh:
        fh.write("# nota: " + SECRET + "\n" + "\n".join("\t".join(r) for r in rows) + "\n")
    rc, out, err = w.cn("import-triage", tsv)
    if rc != 0 or out["cards"] != 2 or out["rows_skipped"] != 2 or out["edges_not_found"] != 1 or os.path.exists(w.nodes):
        return f"dry-run: rc {rc}, {str(out)[:300]} ({err[:200]})"
    if SECRET in json.dumps(out, ensure_ascii=False) + err:
        return "o conteúdo da triagem vazou na saída"
    rc, out, err = w.cn("import-triage", tsv, "--apply")
    rc2, _, _ = w.cn("import-triage", tsv, "--apply")
    want = [("DEPENDS_ON", "depende-de", "SAC-14")] + [("TRACES_TO", "mae-de", f"SAC-{n}") for n in (12, 13, 15)]
    n = w.node("SAC-11")
    if rc or rc2 or w.edges("SAC-11") != want or n["node_type"] != "claim" or n["label"] != SECRET:
        return f"--apply: rc {rc}/{rc2}, {w.edges('SAC-11')} ({err[:200]})"
    if w.edges("SAC-12") != [("TRACES_TO", "fatia-de", "SAC-11"), ("TRACES_TO", "nasce de", TEMA)] \
            or SECRET in json.dumps(out, ensure_ascii=False) + err:
        return f"SAC-12: {w.edges('SAC-12')}, ou vazou no --apply"
    return ""


def c_search(tm=None):
    """O provider falso nunca acha nada: o candidato só pode vir dos nós de card."""
    w = World(tm)
    w.new("Zebra xilofone")
    w.new("Outro assunto", "--node", TEMA)
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone")
    got = [c["id"] for c in out["candidates"]["graphs"]] if rc == 1 else None
    if got != ["SAC-1"] or len(w.data()["cards"]) != 2:
        return f"a busca não mostrou o nó do card parecido: rc {rc}, {got} ({err[:200]})"
    rc, out, _ = w.run("item.create", "--title", "Q_TEMA_ABERTO")
    got = [c["id"] for c in out["candidates"]["graphs"]]
    return "" if "SAC-2" in got else f"a busca não achou o card pelo vizinho dele: {got}"


def c_real_store(tm=None):
    """Nenhuma bancada que passa pelo tm.sh grava na pasta de verdade: com um HOME isca, a isca fica vazia."""
    import importlib.util
    path = os.path.join(ROOT, ".claude", "validation", "task-manager-clickup-bench.py")
    if tm and os.path.exists(os.path.join(os.path.dirname(tm), "clickup-bench.py")):
        path = os.path.join(os.path.dirname(tm), "clickup-bench.py")
    bait = tempfile.mkdtemp(dir=SCRATCH)
    spec = importlib.util.spec_from_file_location("clickup_bench", path)
    bench = importlib.util.module_from_spec(spec)
    argv, sys.argv = sys.argv, [path, ROOT]
    old = {k: os.environ.pop(k, None) for k in ("HOME", "XDG_STATE_HOME")}
    os.environ["HOME"] = bait
    try:
        spec.loader.exec_module(bench)
        with bench.Fake() as fake:
            rc, out, err = bench.run(TM_DIR, fake, "item.create", "--title", "Nova", "--list", "L1")
    finally:
        sys.argv = argv
        os.environ.pop("HOME")
        os.environ.update({k: v for k, v in old.items() if v is not None})
    if rc != 0 or "graph" not in (out or {}).get("node", {}):
        return f"a criação da bancada do clickup não gravou nó nenhum: rc {rc}, {out} ({err[:200]})"
    if os.path.exists(os.path.join(bait, ".local")):
        return "a bancada do clickup gravou na pasta de estado do usuário"
    loose, here = [], os.path.join(ROOT, ".claude", "validation")
    for n in sorted(os.listdir(here)):
        if n.startswith("task-manager-") and n.endswith("-bench.py"):
            with open(os.path.join(here, n), encoding="utf-8") as fh:
                src = fh.read()
            if "tm.sh" in src and "TM_CARD_NODES_ROOT" not in src and '"XDG_STATE_HOME":' not in src:
                loose.append(n)
    return f"bancada do tm.sh sem pasta própria para os nós: {loose}" if loose else ""


def c_pulse(tm=None):
    """A linha do pulso, pela função de verdade extraída do baton-pulse.sh, com um medidor falso."""
    w = World(tm)
    pulse = os.path.join(os.path.dirname(w.tm), "baton-pulse.sh") if tm else ""
    if not os.path.exists(pulse):
        pulse = os.path.join(ROOT, ".claude", "validation", "baton-pulse.sh")
    with open(pulse, encoding="utf-8") as fh:
        src = fh.read()
    body = src[src.index("_card_node_section() {"):]
    body = body[:body.index("\n}\n") + 3]
    fake, calls = os.path.join(w.base, "fake.py"), os.path.join(w.base, "calls")
    with open(fake, "w", encoding="utf-8") as fh:
        fh.write(f"import os,sys\nopen({calls!r},'a').write('x')\nprint(os.environ['SAY'])\nsys.exit(int(os.environ['RC']))\n")

    def line(say, rc=0, quiet=0, ttl=0, **env):
        script = (f'FMT=--markdown QUIET={quiet} BACKLOG=1 REPO="{w.repo}" _bsd="{w.base}/bsd" BATON_CARD_NODE_TTL_S={ttl}\n'
                  f'{body}_card_node_section')
        return subprocess.run(["bash", "-uc", script], capture_output=True, text=True,
                              env={**os.environ, "SAY": say, "RC": str(rc), "BATON_CARD_NODE": fake, **env}).stdout
    if "- cards com nó: 1" not in line("cards com nó: 1") or line("cards com nó: 1", quiet=1):
        return "a linha sai no markdown e cala no --quiet sem subida"
    if "SUBIU" not in line("CATRACA SUBIU: 2", quiet=1):
        return "a subida da catraca não fala no --quiet"
    if "NÃO MEDIDO (rc 2)" not in line("NÃO MEDI: rede", rc=2, quiet=1):
        return "a medição que falha tem de dizer NÃO MEDIDO"
    shutil.rmtree(os.path.join(w.base, "bsd"), ignore_errors=True)
    line("NÃO MEDI: rede", rc=2, ttl=600)
    if "- voltou" not in line("voltou", ttl=600) or "cache de" in line("x", rc=2):
        return "a falha foi ao cache e escondeu a medição seguinte"
    before = os.path.getsize(calls)
    if "cache de" not in line("outra", ttl=600) or os.path.getsize(calls) != before:
        return "dentro do prazo a linha vem do cache, sem medir de novo"
    if line("x", BATON_CARD_NODE="", BATON_TM="falso"):
        return "com o task manager falso da bancada o medidor de verdade não pode rodar"
    return ""


CASES = [
    ("node", "--node: nó próprio fora do repo, com trace, aresta e citação no corpo", c_node_flag),
    ("short", "--node com o nome curto do grafo resolve para o caminho", c_short_name),
    ("missing", "--node que não existe: rc 1, nada criado, recibo da busca intacto", c_node_missing),
    ("closed", "armazém que não abre: rc 1 com a cura, nada criado", c_store_closed),
    ("after", "nó que falha depois do card criado: rc 0 com aviso e cura, nunca convite a repetir", c_node_fails_after),
    ("novendor", "sem a kg-ssot: card criado com lacuna declarada; medir é NÃO MEDI", c_no_vendor),
    ("unresolved", "relacionado que não existe fica marcado e não conta como aresta", c_unresolved),
    ("quota", "card local por cota: arestas no grafo dele; o sync as leva ao id remoto", c_quota),
    ("subtask", "subtarefa nasce com nó e aresta para a mãe", c_subtask),
    ("close", "status.transition fecha, reabre e cancela o nó", c_close),
    ("declare", "status.transition declara e tira o card da sessão (SAC-1692)", c_declare),
    ("declarefail", "declaração que falha: rc e saída iguais, aviso de uma linha", c_declare_fails),
    ("declarefifo", "registro que é FIFO ou link: mesmo rc, mesma saída, sem prender", c_declare_fifo),
    ("declarepipe", "pipe de saída fechado: declara e tira do mesmo jeito, rc 120", c_declare_pipe),
    ("declarewait", "trava presa: a resposta sai antes, e a espera soma no máximo 1 s", c_declare_wait),
    ("declaresync", "o card local que sobe leva a declaração ao id remoto", c_declare_sync),
    ("depends", "link.create: DEPENDS_ON no nó de quem depende, e dependencies nos dois sentidos no kg", c_depends),
    ("worknow", "work_now.py: refs estritas, since que fica, KG por repo, registro torto preservado", c_work_now),
    ("kg", "provider kg: aresta no grafo do card, sem segundo nó; Done fecha", c_provider_kg),
    ("measure", "medidor: com nó, citado, sem nó, aresta para fora e divergente", c_measure),
    ("notmeasured", "lista que falha, truncada ou grafo ilegível: NÃO MEDI, nunca zero", c_not_measured),
    ("ratchet", "catraca: desce com a cura, acusa a subida e não esquece", c_ratchet),
    ("reconcile", "reconcile: dry-run não grava; --apply alinha o card fechado por fora", c_reconcile),
    ("ensure", "ensure cria o nó de card antigo e soma arestas sem repetir", c_ensure),
    ("import", "importador: dry-run não grava, nada da triagem vaza, --apply é idempotente", c_import),
    ("evil", "id do provider que sobe de pasta: o card nasce, o nó não, nada fora do armazém", c_evil_id),
    ("search", "a busca de antes de abrir lê os nós de card, pelo título e pelo vizinho", c_search),
    ("real", "nenhuma bancada do tm.sh grava na pasta de verdade dos nós", c_real_store),
    ("worktree", "numa worktree, o medidor lê o provider onde o tm.sh lê e conta o card local", c_worktree),
    ("pulse", "linha do pulso: fala, cala no --quiet, acusa a subida e o NÃO MEDIDO, usa o cache", c_pulse),
]

# Cada mutante reverte UMA cura na cópia (arquivo, trecho original, trecho mutado) e exige que o caso dele reprove.
CN, GATE, QF, WN = "card-node.py", "create-search-gate.py", "quota-fallback.py", "work_now.py"
KGA = os.path.join("adapters", "kg.py")
PLAN = "        plan = cn.preflight(provider, refs, related, parent)\n"
MUTANTS = [
    ("card sem nó", CN, '    if gap:\n        data["node"]', '    if True:\n        data["node"]', "node"),
    ("corpo sem o nó", GATE, "        if refs:\n", "        if False:\n", "node"),
    ("id sem conferência", CN, '        if not key or not CARD_RE.match(str(key)):', '        if not key:', "evil"),
    ("arquivo aberto", CN, "    old = os.umask(0o077)", "    old = os.umask(0o022)", "node"),
    ("busca sem os nós", GATE, 'kg = search_card_nodes(provider, terms, {c["id"] for c in tm}, gaps) + ', "kg = ", "search"),
    ("busca sem o vizinho", CN, 'score(" ".join([node["label"], *refs]))', 'score(node["label"])', "search"),
    ("nó ilegível calado na busca", CN, '            raise Fail(f"o nó de card', '            continue\n            raise Fail(f"o nó de card', "notmeasured"),
    ("bancada na pasta de verdade", "../clickup-bench.py", 'env.update({"TM_CARD_NODES_ROOT": NODES, "TASK_MANAGER_PROVIDER": "clickup", "TM_ENV_FILE": os.path.join(tm_dir', 'env.update({"TASK_MANAGER_PROVIDER": "clickup", "TM_ENV_FILE": os.path.join(tm_dir', "real"),
    ("provider só da worktree", CN, '"--env", env_file(), "--provider"', '"--provider"', "worktree"),
    ("pasta aberta", CN, "os.chmod(root, 0o700)", "os.chmod(root, 0o755)", "node"),
    ("só caminho inteiro", CN, ' or os.path.basename(p) in (name, f"{name}.kg.yaml")', "", "short"),
    ("nó não conferido", CN, "    if nid not in graph_ids(root / hits[0]):", "    if False:", "missing"),
    ("recibo gasto antes", GATE, PLAN + "        before()\n", "        before()\n" + PLAN, "missing"),
    ("armazém sem conferência", CN, "            open_store(nodes_root())\n    except NoVendor", "            pass\n    except NoVendor", "closed"),
    ("falha do nó vira rc 1", CN, 'cura: {cure}")\n    rc = after(data)', 'cura: {cure}")\n        return 1\n    rc = after(data)', "after"),
    ("sem kg-ssot recusa", CN, '        return links, str(exc)\n', '        raise Fail(str(exc))\n', "novendor"),
    ("referência fantasma conta", CN, ' and not n.get("x_unresolved")}', "}", "unresolved"),
    ("sync sem o nó", QF, '                    adopt_node(e["remote"], key)\n', "", "quota"),
    ("vizinho local sem tradução", CN, '(sent(by_id[e["to"]]["x_ref"])', '((by_id[e["to"]]["x_ref"])', "quota"),
    ("subtarefa sem a mãe", CN, "    if parent:\n        links.append", "    if False:\n        links.append", "subtask"),
    ("subtarefa fora do mecanismo", "tm.sh", 'if [ "$1" = "hierarchy.subtask_create" ] || ', "if ", "subtask"),
    ("fechar não fecha o nó", CN, "    if rc == 0 and state and key and not", "    if False and not", "close"),
    ("transição não declara", CN, "        declare_now(key, state, args[0])", "        pass", "declare"),
    ("fechar não tira", CN, "        elif state in CLOSED or", "        elif False or", "declare"),
    ("voltar à fila não tira", CN, ' or state in OPEN_TYPES.split(","):\n            work', ":\n            work", "declare"),
    ("falha da declaração sobe", CN, "    except Exception as exc:  # noqa: BLE001 — cortesia", "    except KeyError as exc:  # cortesia", "declarefail"),
    ("sync sem o id remoto", QF, '"rename", key, ident,', '"rename", key, key,', "declaresync"),
    ("dependência sem aresta", CN, 'if rc == 0 and how in ("blocks", "blocked_by")', "if False", "depends"),
    ("aresta do lado errado", CN, '(a, b) if how == "blocked_by" else (b, a)', '(b, a) if how == "blocked_by" else (a, b)', "depends"),
    ("sem nó, calado", CN, "is None:\n                cure", "is False:\n                cure", "depends"),
    ("kg troca os lados", KGA, 'for t in ("blocked_by", "blocks"))', 'for t in ("blocks", "blocked_by"))', "depends"),
    ("kg diz gravada sem nada", KGA, '"needed_by": by, "recorded": True if on or by else False if whole else None}', '"needed_by": by, "recorded": True}', "depends"),
    ("kg diz que leu tudo", KGA, "else False if whole else None}", "else False}", "depends"),
    ("FIFO prende", WN, " | os.O_NONBLOCK", "", "declarefifo"),
    ("FIFO vale registro", WN, "if stat.S_ISREG(os.fstat(fd).st_mode) else None", "", "declarefifo"),
    ("link vale registro", WN, " | os.O_NOFOLLOW", "", "declarefifo"),
    ("pipe fechado perde a declaração", CN, "    with contextlib.suppress(OSError):      # quem lia", "    if True:      # quem lia", "declarepipe"),
    ("resposta depois da espera", CN, "        sys.stdout.flush()      # a resposta", "        # a resposta", "declarewait"),
    ("cada escrita com a sua espera", CN, "work.clear(session, given, until)", "work.clear(session, given, time.monotonic() + 1.0)", "declarewait"),
    ("espera de 3 s no automático", CN, "until = time.monotonic() + 1.0", "until = time.monotonic() + 3.0", "declarewait"),
    ("a espera ignora o teto recebido", WN, " if until is None else until\n        while", "\n        while", "declarewait"),
    ("sync sem soma", QF, "rename_left = max(0.0, rename_left - (time.monotonic() - t0))", "pass", "declarewait"),
    ("uma sessão torta para o rename", WN, "        except (Fail, OSError) as exc:\n            failed", "        except KeyError as exc:\n            failed", "worknow"),
    ("ref frouxa", WN, "    if not REF_RE.fullmatch(ref):", "    if not REF_RE.match(ref):", "worknow"),
    ("sessão frouxa", WN, '    if not SESSION_RE.fullmatch(session or ""):', "    if not session:", "worknow"),
    ("renovar troca o since", WN, "old.update(renewed_at=now", "old.update(since=now, renewed_at=now", "worknow"),
    ("KG igual em todo repo", WN, ' and (not ref.startswith("KG-") or card["repo"] == repo)', "", "worknow"),
    ("registro torto vira vazio", WN, '        raise Fail(f"registro ilegível: {path}")', "        return []", "worknow"),
    ("registro aberto", WN, "    os.chmod(folder(), 0o700)", "    os.chmod(folder(), 0o755)", "declare"),
    ("cancelado vira done", CN, '"canceled": "superseded"', '"canceled": "done"', "close"),
    ("citado conta como sem nó", CN, "if k not in own and k not in cited]", "if k not in own]", "measure"),
    ("divergência calada", CN, 'not in live and node["status"]', 'in live and node["status"]', "measure"),
    ("truncada vale", CN, ' or data.get("truncated") is not False', "", "notmeasured"),
    ("lista que falha vira zero", CN, '    if r.returncode != 0:\n        raise Fail(f"NÃO MEDI: tm.sh',
     '    if r.returncode != 0:\n        return {"issues": [], "truncated": False}\n        raise Fail(f"NÃO MEDI: tm.sh', "notmeasured"),
    ("catraca esquece", CN, '    if floor is None or m["without_node"] < floor:', "    if True:", "ratchet"),
    ("catraca calada", CN, '"up" if m["without_node"] > floor else', '"up" if False else', "ratchet"),
    ("reconcile grava no dry-run", CN, "            if argv and want !=", "            if want !=", "reconcile"),
    ("aresta repetida", CN, '        if edge not in doc["edges"]:', "        if True:", "ensure"),
    ("importa sem --apply", CN, "    if apply and plan:", "    if plan:", "import"),
    ("título na saída", CN, '"plan": [{"card": p["card"],', '"plan": [{"card": p["card"], "title": p["title"],', "import"),
    ("subida calada no --quiet", PULSE, "&& ! grep -q 'CATRACA SUBIU' <<< \"${_cno}\"", "", "pulse"),
    ("falha vai ao cache", PULSE, '[ "${_cnrc}" = 0 ] && mkdir', "mkdir", "pulse"),
    ("medidor real na bancada do pulso", PULSE, '[ -z "${BATON_TM:-}" ] || [ -n "${BATON_CARD_NODE:-}" ] || return 0', "echo rodou", "pulse"),
]


def attempt(fn, tm=None):
    try:
        return fn(tm)
    except Exception as exc:  # noqa: BLE001 — o caso que estoura é vermelho, nunca some
        return f"exceção {type(exc).__name__}: {exc}"


def main():
    fails, ok, kills = [], 0, 0
    by_key = {k: fn for k, _, fn in CASES}
    for key, desc, fn in CASES:
        if ONLY and key not in ONLY:
            continue
        msg = attempt(fn)
        if msg:
            fails.append(f"({key}) {desc}: {msg}")
        else:
            ok += 1
            print(f"ok   ({key}) {desc}", flush=True)
    clean_bad = []
    if not ONLY:
        clean = build_tree(os.path.join(SCRATCH, "clean"))
        clean_bad = [f"({k}) {m}" for k in sorted({m[4] for m in MUTANTS}) if (m := attempt(by_key[k], None if k == "novendor" else clean))]
        if clean_bad:
            fails.append("cópia limpa NÃO ficou verde: nenhum mutante conta: " + "; ".join(clean_bad))
    for i, (name, fname, old, new, target) in enumerate([] if ONLY or clean_bad else MUTANTS):
        mtm = build_tree(os.path.join(SCRATCH, f"mut-{i}"), vendor=target != "novendor")
        path = os.path.join(mtm, fname)
        with open(path, encoding="utf-8") as fh:
            src = fh.read()
        if src.count(old) != 1:
            fails.append(f"mutante «{name}»: a âncora não está no {fname} exatamente uma vez ({src.count(old)})")
            continue
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(src.replace(old, new))
        msg = attempt(by_key[target], mtm)
        if msg and not msg.startswith("exceção"):
            kills += 1
            print(f"ok   mutante «{name}» morde ({target})", flush=True)
        elif msg:
            fails.append(f"mutante «{name}» quebrou o arranjo em vez de morder ({target}): {msg}")
        else:
            fails.append(f"mutante «{name}» NÃO morde: o caso ({target}) ficou verde")
    shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print(f"FALHA ({len(fails)}):\n" + "\n".join(f"- {f}" for f in fails))
    print(f"task-manager-card-node-bench: {ok}/{len(CASES)} caso(s) verdes; {kills}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'vermelha' if clean_bad else 'verde'}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
