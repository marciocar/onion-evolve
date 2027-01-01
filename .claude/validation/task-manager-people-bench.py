#!/usr/bin/env python3
"""Bancada OFFLINE dos verbos de pessoa do tm.sh (SAC-1007) nos três executáveis: linear.py, clickup.py e kg.py.

Roda pela família run_task_manager_people_selftests do lint-selftest.sh. Nenhuma chamada sai da máquina:
  · Linear: GraphQL FALSO em loopback (costura TM_LINEAR_ENDPOINT, só 127.0.0.1), com o que o schema vivo de 2026-12-08
    mostrou: assigneeId no create e no update, issueSubscribe(id, userId), users(filter:{email|name|displayName}) e
    IssueFilter.assignee.null;
  · ClickUp: REST FALSO em loopback (costura TM_CLICKUP_ENDPOINT), com o que a referência v2 diz: assignees:[int] no
    create, assignees {add, rem} e watchers {add, rem} no PUT (os dois com add e rem), membros em GET /team, o dono do
    token em GET /user, e GET /team/{id}/task sem filtro de sem-responsável;
  · kg: o armazém real (kg_store da kg-ssot vendorizada) num diretório temporário.
Botões do falso: `ignore_update` (o update diz sucesso e não aplica), `refuse_watch` (o seguidor é aceito e não aplicado,
a recusa que o hub relatou em 2026-12-08 no ClickUp).
O que esta bancada NÃO prova: que o Linear e o ClickUp reais se comportam como os falsos. O Linear foi medido ao vivo em
2026-12-08 (linear.md); o ClickUp não tem chave no core e segue `unverified`.

Três partes, no molde das bancadas do ClickUp e do kg:
  1. CASOS pelo tm.sh, um por comportamento;
  2. CÓPIA LIMPA: a árvore copiada roda os casos-alvo dos mutantes e TEM de ficar verde antes de qualquer mutante contar;
  3. MUTANTES: cada um reverte UMA cura na cópia e EXIGE que o caso dela reprove.
Saída: `ok   …` por caso verde, `FALHA (n):` no fim; última linha com as contagens; rc 0 ou 1.
"""
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import urllib.parse

ROOT = (sys.argv[1] if len(sys.argv) > 1 else
        subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or os.getcwd())
TM_DIR = os.path.join(ROOT, ".claude/utils/task-manager")
VENDOR = os.path.join(ROOT, "vendor", "kg-ssot", "tools")
LIN_KEY = "lin_fake_people"
CU_TOKEN = "pk_fake_people"
TEAM = "00000000-0000-4000-8000-00000000000a"
OLD_UUID = "00000000-0000-4000-8000-0000000000aa"     # usuário inativo, citado pelo id
HEADER = "id\ttitle\tstate\tcreated_at\turl"


# ── o Linear falso ───────────────────────────────────────────────────────────────────────────────────────
def lin_seed():
    users = [
        {"id": "u-ana", "name": "Ana", "displayName": "ana", "email": "ana@example.com", "active": True},
        {"id": "u-bia1", "name": "Bia", "displayName": "bia", "email": "bia@example.com", "active": True},
        {"id": "u-bia2", "name": "Bia", "displayName": "bia.s", "email": "bia.s@example.com", "active": True},
        {"id": OLD_UUID, "name": "Saiu", "displayName": "saiu", "email": "saiu@example.com", "active": False},
        {"id": "u-old", "name": "Velho", "displayName": "velho", "email": "velho@example.com", "active": False},
    ]

    def issue(n, assignee=None, stype="backlog", desc=""):
        return {"id": f"uuid-{n}", "identifier": f"SAC-{n}", "title": f"Issue {n}", "url": f"https://app.example/{n}",
                "description": desc, "createdAt": "2026-12-01T00:00:00.000Z", "assignee": assignee, "subscribers": [],
                "state": {"name": stype.title(), "type": stype}}
    issues = [issue(1), issue(2, assignee="u-ana"), issue(3, desc="Solicitante: Bia <bia@example.com>\n\ncorpo"),
              issue(4, stype="completed"), issue(5, stype="canceled")]
    return {"users": users, "issues": issues, "log": [], "ignore_update": False, "refuse_watch": False, "n": 100}


class LinHandler(http.server.BaseHTTPRequestHandler):
    store = None

    def log_message(self, *a):
        pass

    def _reply(self, obj):
        raw = json.dumps(obj).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_POST(self):
        st = self.store
        req = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8"))
        q, v = req["query"], req.get("variables") or {}
        st["log"].append({"query": q, "variables": v})
        if self.headers.get("Authorization") != LIN_KEY:
            return self._reply({"errors": [{"message": "auth"}]})
        U = {u["id"]: u for u in st["users"]}
        by_ident = {i["identifier"]: i for i in st["issues"]}
        by_id = {i["id"]: i for i in st["issues"]}

        def find(ident):
            return by_ident.get(ident) or by_id.get(ident)

        def full(i):
            out = dict(i)
            out["assignee"] = U.get(i["assignee"]) if i["assignee"] else None
            out["subscribers"] = {"nodes": [U[s] for s in i["subscribers"]]}
            out.update({"team": {"id": TEAM, "key": "SAC", "name": "Sac"}, "project": None, "parent": None,
                        "labels": {"nodes": []}, "priority": 0, "priorityLabel": "No priority", "updatedAt": i["createdAt"],
                        "estimate": None, "startedAt": None, "completedAt": None, "canceledAt": None, "dueDate": None,
                        "children": {"nodes": []}})
            return out

        if "viewer" in q:
            return self._reply({"data": {"viewer": U["u-ana"]}})
        if "user(id" in q:
            if v.get("id") not in U:      # o Linear responde entidade ausente com erro, não com null
                return self._reply({"errors": [{"message": "Entity not found: User"}]})
            return self._reply({"data": {"user": U[v["id"]]}})
        if "users(" in q:
            f = v.get("f") or {}

            def ok(u):
                def m(cond, field):
                    if "eqIgnoreCase" in cond:
                        return (u.get(field) or "").lower() == cond["eqIgnoreCase"].lower()
                    if "containsIgnoreCase" in cond:
                        return cond["containsIgnoreCase"].lower() in (u.get(field) or "").lower()
                    if "eq" in cond:
                        return u.get(field) == cond["eq"]
                    raise ValueError(cond)

                def ev(node):
                    if "and" in node:
                        return all(ev(x) for x in node["and"])
                    if "or" in node:
                        return any(ev(x) for x in node["or"])
                    return all(m(c, k) for k, c in node.items())
                return ev(f) if f else True
            nodes = [u for u in st["users"] if ok(u)]
            return self._reply({"data": {"users": {"nodes": nodes, "pageInfo": {"hasNextPage": False, "endCursor": None}}}})
        if "issueSubscribe" in q:
            i = find(v["id"])
            if i and not st["refuse_watch"] and v["u"] not in i["subscribers"]:
                i["subscribers"].append(v["u"])
            return self._reply({"data": {"issueSubscribe": {"success": bool(i)}}})
        if "issueUpdate" in q:
            i = find(v["id"])
            if "assigneeId" in v["in"] and not st["ignore_update"]:
                i["assignee"] = v["in"]["assigneeId"]
            return self._reply({"data": {"issueUpdate": {"success": True, "issue": full(i)}}})
        if "issueCreate" in q:
            st["n"] += 1
            inp = v["in"]
            i = {"id": f"uuid-{st['n']}", "identifier": f"SAC-{st['n']}", "title": inp["title"], "url": "https://app.example/n",
                 "description": inp.get("description") or "", "createdAt": "2026-12-08T00:00:00.000Z",
                 "assignee": inp.get("assigneeId"), "subscribers": ["u-ana"], "state": {"name": "Backlog", "type": "backlog"}}
            st["issues"].append(i)
            return self._reply({"data": {"issueCreate": {"success": True, "issue": full(i)}}})
        if "issues(" in q:
            f = v.get("f") or {}
            rows = st["issues"]
            if (f.get("assignee") or {}).get("null") is True:
                rows = [i for i in rows if not i["assignee"]]
            tcond = ((f.get("state") or {}).get("type") or {})
            if "nin" in tcond:
                rows = [i for i in rows if i["state"]["type"] not in tcond["nin"]]
            if "in" in tcond:
                rows = [i for i in rows if i["state"]["type"] in tcond["in"]]
            nodes = [{"identifier": i["identifier"], "title": i["title"], "url": i["url"], "createdAt": i["createdAt"],
                      "state": i["state"]} for i in rows]
            if st.get("cut"):   # página vazia que diz haver mais e não dá cursor: quem para aí não leu tudo
                return self._reply({"data": {"issues": {"nodes": [], "pageInfo": {"hasNextPage": True, "endCursor": None}}}})
            return self._reply({"data": {"issues": {"nodes": nodes, "pageInfo": {"hasNextPage": False, "endCursor": None}}}})
        if "issue(id" in q:
            i = find(v.get("id"))
            return self._reply({"data": {"issue": full(i) if i else None}})
        return self._reply({"errors": [{"message": "consulta que o falso não conhece"}]})


# ── o ClickUp falso ──────────────────────────────────────────────────────────────────────────────────────
def cu_seed():
    members = [{"user": {"id": 11, "username": "ana", "email": "ana@example.com"}},
               {"user": {"id": 12, "username": "bia", "email": "bia@example.com"}},
               {"user": {"id": 13, "username": "bia", "email": "bia.s@example.com"}}]

    def task(i, assignees=(), desc=""):
        return {"id": i, "name": f"Task {i}", "markdown_description": desc, "text_content": desc,
                "status": {"status": "to do", "type": "open"}, "priority": None, "list": {"id": "L1", "name": "Sprint"},
                "assignees": [m["user"] for m in members if m["user"]["id"] in assignees], "watchers": [],
                "tags": [], "url": f"https://app.example/t/{i}", "date_created": "1764547200000", "parent": None}
    tasks = {"t0000001": task("t0000001", (12,)), "t0000002": task("t0000002", (11,)),
             "t0000003": task("t0000003", (), "Solicitante: bia <bia@example.com>\n\ncorpo"), "t0000004": task("t0000004")}
    return {"members": members, "tasks": tasks, "log": [], "refuse_watch": False, "refuse_assign": False, "race": None, "paged": False, "n": 0,
            "blind": False}     # blind: depois de um create, toda leitura de task volta 502


class CuHandler(http.server.BaseHTTPRequestHandler):
    store = None

    def log_message(self, *a):
        pass

    def _reply(self, code, obj):
        raw = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _handle(self, method):
        st = self.store
        u = urllib.parse.urlsplit(self.path)
        n = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(n).decode("utf-8")) if n else None
        st["log"].append({"method": method, "path": u.path, "body": body})
        if self.headers.get("Authorization") != CU_TOKEN:
            return self._reply(401, {"err": "Token invalid", "ECODE": "OAUTH_025"})
        parts = u.path[len("/api/v2/"):].split("/")
        T = st["tasks"]
        M = {m["user"]["id"]: m["user"] for m in st["members"]}
        if parts == ["team"]:
            return self._reply(200, {"teams": [{"id": "W1", "name": "Workspace", "members": st["members"]}]})
        if parts == ["user"]:
            return self._reply(200, {"user": M[11]})
        if len(parts) == 2 and parts[0] == "task" and method == "GET":
            if st["blind"] and st["n"]:
                return self._reply(502, {"err": "bad gateway"})
            t = T.get(parts[1])
            return self._reply(200, t) if t else self._reply(404, {"err": "Task not found", "ECODE": "ITEM_013"})
        if len(parts) == 2 and parts[0] == "task" and method == "PUT":
            t = T.get(parts[1])
            if st["race"]:      # outra pessoa mexe entre a leitura e o PUT
                t["assignees"] = [M[i] for i in st["race"]]
            for key in ("assignees", "watchers"):
                if key in body:
                    d = body[key]
                    if not isinstance(d, dict) or "add" not in d or "rem" not in d:   # add e rem obrigatórios (v2)
                        return self._reply(400, {"err": f"{key} requires add and rem", "ECODE": "INPUT_001"})
                    if key == "watchers" and st["refuse_watch"]:
                        continue                                    # aceito e não aplicado: a recusa do hub
                    if key == "assignees" and st["refuse_assign"]:
                        continue                                    # 200 sem efeito: só a releitura mostra
                    ids = [x["id"] for x in t[key] if x["id"] not in d["rem"]]
                    ids += [i for i in d["add"] if i not in ids]
                    t[key] = [M[i] for i in ids]
            return self._reply(200, t)
        if len(parts) == 3 and parts[0] == "list" and parts[2] == "task" and method == "POST":
            if "watchers" in body:                                 # o create NÃO aceita watchers (v2)
                return self._reply(400, {"err": "watchers not allowed on create", "ECODE": "INPUT_002"})
            st["n"] += 1
            tid = f"k{st['n']:07d}"
            t = {"id": tid, "name": body["name"], "markdown_description": body.get("markdown_content", ""),
                 "text_content": body.get("markdown_content", ""), "status": {"status": "to do", "type": "open"},
                 "priority": None, "list": {"id": "L1", "name": "Sprint"},
                 "assignees": [M[i] for i in body.get("assignees", [])], "watchers": [], "tags": [],
                 "url": f"https://app.example/t/{tid}", "date_created": "1765152000000", "parent": None}
            T[tid] = t
            return self._reply(200, t)
        if len(parts) == 3 and parts[0] == "team" and parts[2] == "task" and method == "GET":
            if st["paged"]:   # página 0 só com atribuídas, o resto depois: quem para na 0 não viu as sem dono
                page = int((urllib.parse.parse_qs(u.query).get("page") or ["0"])[0])
                chunk = [t for t in T.values() if bool(t["assignees"]) == (page == 0)]
                return self._reply(200, {"tasks": chunk, "last_page": page >= 1})
            return self._reply(200, {"tasks": list(T.values()), "last_page": True})
        return self._reply(404, {"err": "Route not found", "ECODE": "APP_001"})

    def do_GET(self):
        self._handle("GET")

    def do_POST(self):
        self._handle("POST")

    def do_PUT(self):
        self._handle("PUT")


class Fake:
    def __init__(self, kind):
        self.kind = kind

    def __enter__(self):
        self.store = lin_seed() if self.kind == "linear" else cu_seed()
        base = LinHandler if self.kind == "linear" else CuHandler
        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), type("H", (base,), {"store": self.store}))
        self.port = self.srv.server_address[1]
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        return self

    def __exit__(self, *a):
        self.srv.shutdown()
        self.srv.server_close()

    def mutations(self, word):
        return [r for r in self.store["log"] if word in r.get("query", "")]

    def calls(self, method, prefix=""):
        return [r for r in self.store["log"] if r.get("method") == method and r["path"].startswith("/api/v2/" + prefix)]


# ── rodar o tm.sh como a sessão roda ─────────────────────────────────────────────────────────────────────
SCRATCH = tempfile.mkdtemp(prefix="tm-people-bench-")


# Buscar antes de abrir card (SAC-1233) e origem obrigatória (SAC-1295): o tm.sh recusa o item.create sem --related ou
# --no-match e sem --origin. Esta bancada mede os verbos de pessoa, não o portão (a bancada dele é a
# task-manager-create-search-bench.py): declara uma relação fixa e a origem «pedido», como a bancada do kg, e confere o
# rodapé que o portão grava no corpo.
GATE_FOOTER = "Relacionados (busca antes de abrir): BENCH-0\n\nOrigem: pedido"


def gated(args):
    args = list(args)
    if args[:1] == ["item.create"] and "--related" not in args and "--no-match" not in args:
        args += ["--related", "BENCH-0"]
    if args[:1] == ["item.create"] and "--origin" not in args:
        args += ["--origin", "pedido"]
    return args


def run(tm_dir, provider, fake, *args, env_extra=None, kg_root=None):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS"))}
    # o nó do card (SAC-1244) nasce num armazém descartável, nunca no grafo do repo
    env.update({"TASK_MANAGER_PROVIDER": provider, "TM_ENV_FILE": os.path.join(SCRATCH, "nao-existe.env"), "LC_ALL": "C.UTF-8",
                "TM_CARD_NODES_ROOT": os.path.join(SCRATCH, "card-nodes")})
    if provider == "linear":
        env.update({"LINEAR_API_KEY": LIN_KEY, "LINEAR_TEAM_ID": TEAM, "TM_LINEAR_NO_PAUSE": "1",
                    "TM_LINEAR_ENDPOINT": f"http://127.0.0.1:{fake.port}/graphql" if fake else "http://127.0.0.1:1/graphql"})
    elif provider == "clickup":
        env.update({"CLICKUP_API_TOKEN": CU_TOKEN, "CLICKUP_WORKSPACE_ID": "W1", "CLICKUP_DEFAULT_LIST_ID": "L1",
                    "TM_CLICKUP_ENDPOINT": f"http://127.0.0.1:{fake.port}/api/v2" if fake else "http://127.0.0.1:1/api/v2"})
    elif kg_root:
        env["KG_TASKS_ROOT"] = kg_root
    env.update(env_extra or {})
    try:
        p = subprocess.run(["bash", os.path.join(tm_dir, "tm.sh"), *gated(args)], capture_output=True, text=True, env=env,
                           timeout=60, cwd=SCRATCH)
    except subprocess.TimeoutExpired:
        return 124, None, "", "timeout"
    try:
        out = json.loads(p.stdout) if p.stdout.strip().startswith("{") else None
    except ValueError:
        out = None
    return p.returncode, out, p.stdout, p.stderr.strip()


def tsv_ids(raw):
    lines = raw.strip("\n").split("\n") if raw.strip() else []
    return (lines[0] if lines else ""), [ln.split("\t")[0] for ln in lines[1:]]


def bad(checks):
    return "; ".join(m for ok, m in checks if not ok)


# ── casos do Linear ─────────────────────────────────────────────────────────────────────────────────────
def l_set(d):
    with Fake("linear") as f:
        rc, out, _, err = run(d, "linear", f, "assignee.set", "SAC-1", "ana@example.com")
        muts = f.mutations("issueUpdate")
        now = f.store["issues"][0]["assignee"]
    return bad([(rc == 0, f"rc={rc} {err[:120]}"), (len(muts) == 1 and muts[0]["variables"]["in"] == {"assigneeId": "u-ana"},
                 f"mutação {muts and muts[0]['variables']}"), (now == "u-ana", f"gravado {now}"),
                (out and out.get("verified") is True and (out.get("assignee") or {}).get("id") == "u-ana", f"saída {out}")])


def l_unchanged(d):
    with Fake("linear") as f:
        rc, out, _, err = run(d, "linear", f, "assignee.set", "SAC-2", "ana@example.com")
        muts = f.mutations("issueUpdate")
    return bad([(rc == 0 and out and out.get("unchanged") is True, f"rc={rc} {out} {err[:80]}"), (not muts, f"{len(muts)} mutação(ões)")])


def l_clear(d):
    with Fake("linear") as f:
        rc, out, _, err = run(d, "linear", f, "assignee.set", "SAC-2", "--clear")
        muts = f.mutations("issueUpdate")
    return bad([(rc == 0 and out and out["assignee"] is None, f"rc={rc} {err[:80]}"),
                (muts and muts[0]["variables"]["in"] == {"assigneeId": None}, "assigneeId null não foi")])


def l_reread(d):
    with Fake("linear") as f:
        f.store["ignore_update"] = True
        rc, _, _, err = run(d, "linear", f, "assignee.set", "SAC-1", "ana@example.com")
    return "" if rc == 1 and "releitura" in err else f"success sem efeito passou: rc={rc} {err[:120]}"


def l_ambiguous(d):
    with Fake("linear") as f:
        rc, _, _, err = run(d, "linear", f, "assignee.set", "SAC-1", "Bia")
        muts = f.mutations("issueUpdate")
    return bad([(rc == 1 and "ambígua" in err and "bia.s@example.com" in err, f"rc={rc} {err[:120]}"), (not muts, "escreveu")])


def l_not_found(d):
    with Fake("linear") as f:
        rc, _, _, err = run(d, "linear", f, "assignee.set", "SAC-1", "velho@example.com")   # inativo não conta
        muts = f.mutations("issueUpdate")
    return bad([(rc == 1 and "não encontrada" in err, f"rc={rc} {err[:120]}"), (not muts, "escreveu")])


def l_watcher(d):
    with Fake("linear") as f:
        rc1, out1, _, err = run(d, "linear", f, "watcher.add", "SAC-1", "bia@example.com")
        rc2, out2, _, _ = run(d, "linear", f, "watcher.add", "SAC-1", "bia@example.com")
        muts = f.mutations("issueSubscribe")
    return bad([(rc1 == 0 and out1 and out1.get("verified") is True, f"1ª rc={rc1} {err[:100]}"),
                (rc2 == 0 and out2 and out2.get("unchanged") is True, f"2ª rc={rc2} {out2}"),
                (len(muts) == 1 and muts[0]["variables"] == {"id": "uuid-1", "u": "u-bia1"}, f"mutações {[m['variables'] for m in muts]}")])


def l_watcher_refused(d):
    with Fake("linear") as f:
        f.store["refuse_watch"] = True
        rc, _, _, err = run(d, "linear", f, "watcher.add", "SAC-1", "bia@example.com")
    return "" if rc == 1 and "seguidores" in err else f"seguidor não aplicado passou: rc={rc} {err[:120]}"


def l_list(d):
    with Fake("linear") as f:
        rc1, out1, _, e1 = run(d, "linear", f, "assignee.list", "SAC-3")
        rc2, out2, _, e2 = run(d, "linear", f, "assignee.list")
    return bad([(rc1 == 0 and out1 and out1["requester"] == "Bia <bia@example.com>" and out1["assignee"] is None,
                 f"card: rc={rc1} {out1} {e1[:80]}"),
                (rc2 == 0 and out2 and out2["count"] == 3 and "velho@example.com" not in json.dumps(out2),
                 f"diretório: rc={rc2} {out2 and out2['count']} {e2[:80]}")])


def l_unassigned(d):
    with Fake("linear") as f:
        rc, _, raw, err = run(d, "linear", f, "assignee.unassigned")
        rcj, outj, _, _ = run(d, "linear", f, "assignee.unassigned", "--format", "json")
        for i in f.store["issues"]:
            i["assignee"] = i["assignee"] or "u-ana"
        rc0, _, raw0, _ = run(d, "linear", f, "assignee.unassigned")
        rcb, _, _, _ = run(d, "linear", f, "assignee.unassigned", "--format", "xml")
    head, ids = tsv_ids(raw)
    return bad([(rc == 3 and head == HEADER and ids == ["SAC-1", "SAC-3"], f"achado: rc={rc} {head!r} {ids} {err[:80]}"),
                (rcj == 3 and outj and outj["count"] == 2, f"json rc={rcj}"),
                (rc0 == 0 and tsv_ids(raw0) == (HEADER, []), f"nenhum: rc={rc0} {raw0[:80]!r}"), (rcb == 2, f"--format xml rc={rcb}")])


def l_create(d):
    with Fake("linear") as f:
        rc, out, _, err = run(d, "linear", f, "item.create", "--title", "Nova", "--description", "corpo",
                              "--assignee", "ana@example.com", "--requester", "bia@example.com")
        cr = f.mutations("issueCreate")
        sub = f.mutations("issueSubscribe")
    inp = cr[0]["variables"]["in"] if cr else {}
    return bad([(rc == 0, f"rc={rc} {err[:120]}"), (inp.get("assigneeId") == "u-ana", f"assigneeId {inp.get('assigneeId')}"),
                (inp.get("description") == "Solicitante: bia <bia@example.com>\n\ncorpo\n\n" + GATE_FOOTER, f"descrição {inp.get('description')!r}"),
                (sub and sub[0]["variables"]["u"] == "u-bia1", "solicitante não inscrito"),
                (out and out.get("watcher_applied") is True, f"watcher_applied {out and out.get('watcher_applied')}"),
                ("aviso" not in err, "avisou com --assignee")])


def l_guard(d):
    with Fake("linear") as f:
        rcr, _, _, er = run(d, "linear", f, "item.create", "--title", "X", env_extra={"TM_ASSIGNEE_GUARD": "refuse"})
        n_after_refuse = len(f.store["log"])
        rcw, _, _, ew = run(d, "linear", f, "item.create", "--title", "Y")
        rci, _, _, _ = run(d, "linear", f, "item.create", "--title", "Z", env_extra={"TM_ASSIGNEE_GUARD": "talvez"})
    return bad([(rcr == 2 and n_after_refuse == 0, f"refuse: rc={rcr} requisições={n_after_refuse} {er[:80]}"),
                (rcw == 0 and "aviso: item.create sem --assignee" in ew, f"warn: rc={rcw} {ew[:80]}"), (rci == 2, f"inválido rc={rci}")])


def _guard_file():
    p = os.path.join(SCRATCH, "repo-guard.conf")
    with open(p, "w", encoding="utf-8") as fh:
        fh.write("TM_ASSIGNEE_GUARD=refuse\n")
    return {"TM_ENV_FILE": p}


def l_guard_file(d):
    with Fake("linear") as f:
        rc, _, _, err = run(d, "linear", f, "item.create", "--title", "X", env_extra=_guard_file())
        n = len(f.store["log"])
    return "" if rc == 2 and n == 0 else f"guarda lida da configuração do repo: rc={rc} requisições={n} {err[:100]}"


def _unreadable(d, provider, create_calls):
    """Configuração que existe e não se lê, com chave e destino no ambiente: a criação simples segue, com aviso."""
    p = os.path.join(SCRATCH, "ilegivel-remoto.conf")
    with open(p, "w", encoding="utf-8") as fh:
        fh.write("TM_ASSIGNEE_GUARD=refuse\n")
    env = {"TM_ENV_FILE": p, "HOME": SCRATCH}
    os.chmod(p, 0)
    try:
        if os.access(p, os.R_OK):
            return "o caso não se monta como root: a configuração ilegível se lê"
        with Fake(provider) as f:
            rc, out, _, err = run(d, provider, f, "item.create", "--title", "X", env_extra=env)
            rcp, _, _, ep = run(d, provider, f, "item.create", "--title", "Y", "--assignee", "ana@example.com", env_extra=env)
            made = len(create_calls(f))
            rcr, _, _, er = run(d, provider, f, "item.create", "--title", "Z", env_extra={**env, "TM_ASSIGNEE_GUARD": "refuse"})
            after = len(create_calls(f))
            key = {"linear": "LINEAR_API_KEY", "clickup": "CLICKUP_API_TOKEN"}[provider]
            rck, _, _, ek = run(d, provider, f, "assignee.list", env_extra={**env, key: ""})
    finally:
        os.chmod(p, 0o600)
    return bad([(rc == 0 and out is not None, f"criação simples: rc={rc} {err[-160:]}"),
                ("não consegui ler" in err and "sem --assignee" in err, f"sem o aviso: {err[-160:]}"),
                (rcp == 0 and made == 2, f"com --assignee: rc={rcp} creates={made} {ep[-120:]}"),
                (rcr == 2 and after == made, f"refuse no ambiente: rc={rcr} creates={after} {er[-120:]}"),
                (rck == 2 and "Traceback" not in ek, f"chave só no arquivo ilegível: rc={rck} {ek[-120:]}")])


def l_guard_unreadable(d):
    return _unreadable(d, "linear", lambda f: f.mutations("issueCreate"))


def l_person_uuid(d):
    ghost = "00000000-0000-4000-8000-0000000000bb"
    checks = []
    with Fake("linear") as f:
        for ref, why in ((OLD_UUID, "inactive"), ("velho@example.com", "inactive"), (ghost, "not_found"), ("Bia", "ambiguous")):
            rc, out, _, err = run(d, "linear", f, "item.create", "--title", "X", "--requester", ref)
            got = {k: (out or {}).get(k) for k in ("reason", "role", "person", "why")}
            checks.append((rc == 1 and got == {"reason": "person", "role": "requester", "person": ref, "why": why},
                           f"{ref}: rc={rc} {got} {err[-120:]}"))
        checks.append((not f.mutations("issueCreate"), "escreveu"))
    return bad(checks)


def l_resolve(d):
    with Fake("linear") as f:
        rc, out, _, err = run(d, "linear", f, "assignee.list", "--resolve", "me")
        rcx, _, _, _ = run(d, "linear", f, "assignee.list", "--resolve", "ninguem@example.com")
        rcu, _, _, _ = run(d, "linear", f, "assignee.list", "--resolve", "me", "--query", "x")
    return bad([(rc == 0 and out and [p["id"] for p in out["people"]] == ["u-ana"], f"me: rc={rc} {out} {err[:80]}"),
                (rcx == 1, f"inexistente rc={rcx}"), (rcu == 2, f"--resolve com --query rc={rcu}")])


def l_create_bad_person(d):
    with Fake("linear") as f:
        rc, _, _, err = run(d, "linear", f, "item.create", "--title", "X", "--assignee", "ninguem@example.com")
        cr = f.mutations("issueCreate")
    return "" if rc == 1 and not cr else f"pessoa inexistente: rc={rc} creates={len(cr)} {err[:100]}"


def l_unassigned_incomplete(d):
    with Fake("linear") as f:
        f.store["cut"] = True
        rc, _, raw, err = run(d, "linear", f, "assignee.unassigned")
    return "" if rc == 1 and "incompleta" in err else f"paginação cortada sem achado: rc={rc} {raw[:60]!r} {err[:80]}"


# ── casos do ClickUp ────────────────────────────────────────────────────────────────────────────────────
def c_set(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "assignee.set", "t0000001", "ana@example.com")
        puts = f.calls("PUT", "task/t0000001")
    return bad([(rc == 0 and out and out.get("verified") is True, f"rc={rc} {err[:120]}"),
                (puts and puts[0]["body"] == {"assignees": {"add": [11], "rem": [12]}}, f"PUT {puts and puts[0]['body']}"),
                (out and [a["id"] for a in out["assignees"]] == [11], f"relido {out and out['assignees']}")])


def c_delta(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "assignee.set", "t0000001", "--add", "ana@example.com")
        rc2, out2, _, err2 = run(d, "clickup", f, "assignee.set", "t0000001", "--remove=bia@example.com", "--add", "bia.s@example.com")
        puts = [p["body"] for p in f.calls("PUT", "task/t0000001")]
    return bad([(rc == 0 and out and out.get("verified") is True, f"--add: rc={rc} {err[:120]}"),
                (out and sorted(a["id"] for a in out["assignees"]) == [11, 12], f"--add apagou: {out and out['assignees']}"),
                (rc2 == 0 and out2 and sorted(a["id"] for a in out2["assignees"]) == [11, 13], f"troca: rc={rc2} {err2[:120]}"),
                (puts == [{"assignees": {"add": [11], "rem": []}}, {"assignees": {"add": [13], "rem": [12]}}], f"PUT {puts}")])


def c_delta_unchanged(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "assignee.set", "t0000001", "--add", "bia@example.com", "--remove", "ana@example.com")
        puts = f.calls("PUT")
    return bad([(rc == 0 and out and out.get("unchanged") is True, f"rc={rc} {err[:120]}"), (not puts, "PUT sem necessidade")])


def c_delta_usage(d):
    out = []
    with Fake("clickup") as f:
        for a in (["ana@example.com", "--add", "bia@example.com"], ["--clear", "--add", "ana@example.com"], ["--add"],
                  ["--add", "--remove", "ana@example.com"], ["--add", "me", "--remove", "ana@example.com"]):
            rc, _, _, err = run(d, "clickup", f, "assignee.set", "t0000001", *a)
            out.append((rc == 2, f"{a}: rc={rc} {err[:80]}"))
        out.append((not f.calls("PUT"), "escreveu"))
    return bad(out)


def c_delta_repeat(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "assignee.set", "t0000004", "--add", "ana@example.com", "--add", "bia@example.com")
        rc2, out2, _, err2 = run(d, "clickup", f, "assignee.set", "t0000004", "--remove", "ana@example.com", "--remove", "bia@example.com")
    return bad([(rc == 0 and out and sorted(a["id"] for a in out["assignees"]) == [11, 12], f"--add 2×: rc={rc} {err[:120]}"),
                (rc2 == 0 and out2 and out2["assignees"] == [], f"--remove 2×: rc={rc2} {err2[:120]}")])


def c_delta_race(d):
    res = []
    for race, a in (([12], ["--add", "ana@example.com", "--remove", "bia@example.com"]),
                    ([11, 12, 13], ["--add", "bia@example.com", "--remove", "bia.s@example.com"])):
        with Fake("clickup") as f:
            f.store["tasks"]["t0000001"]["assignees"] = [m["user"] for m in f.store["members"] if m["user"]["id"] in ((11, 12) if len(race) == 1 else (11,))]
            f.store["race"] = race
            rc, _, _, err = run(d, "clickup", f, "assignee.set", "t0000001", *a)
            res.append((rc == 1 and "voltaram" in err, f"{race}: disse que conferiu e o citado não está como pedido: rc={rc} {err[:120]}"))
    return bad(res)


def c_delta_ignored(d):
    res = []
    with Fake("clickup") as f:
        f.store["refuse_assign"] = True
        for a in (["--add", "ana@example.com"], ["--remove", "bia@example.com"]):
            rc, _, _, err = run(d, "clickup", f, "assignee.set", "t0000001", *a)
            res.append((rc == 1 and "voltaram" in err, f"{a} não aplicado passou: rc={rc} {err[:120]}"))
    return bad(res)


def c_unchanged(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "assignee.set", "t0000002", "me")
        puts = f.calls("PUT")
    return bad([(rc == 0 and out and out.get("unchanged") is True, f"rc={rc} {err[:80]}"), (not puts, "PUT sem necessidade")])


def c_ambiguous(d):
    with Fake("clickup") as f:
        rc, _, _, err = run(d, "clickup", f, "assignee.set", "t0000001", "bia")
        puts = f.calls("PUT")
    return bad([(rc == 1 and "ambígua" in err, f"rc={rc} {err[:120]}"), (not puts, "escreveu")])


def c_watcher(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "watcher.add", "t0000004", "bia@example.com")
        puts = f.calls("PUT")
    return bad([(rc == 0 and out and out.get("verified") is True, f"rc={rc} {err[:120]}"),
                (puts and puts[0]["body"] == {"watchers": {"add": [12], "rem": []}}, f"PUT {puts and puts[0]['body']}")])


def c_watcher_refused(d):
    with Fake("clickup") as f:
        f.store["refuse_watch"] = True
        rc, _, _, err = run(d, "clickup", f, "watcher.add", "t0000004", "bia@example.com")
    return "" if rc == 1 and "não voltou" in err else f"seguidor não aplicado passou: rc={rc} {err[:120]}"


def c_unassigned(d):
    with Fake("clickup") as f:
        rc, _, raw, err = run(d, "clickup", f, "assignee.unassigned")
        for t in f.store["tasks"].values():
            t["assignees"] = t["assignees"] or [f.store["members"][0]["user"]]
        rc0, _, raw0, _ = run(d, "clickup", f, "assignee.unassigned")
    head, ids = tsv_ids(raw)
    return bad([(rc == 3 and head == HEADER and ids == ["t0000003", "t0000004"], f"achado: rc={rc} {ids} {err[:80]}"),
                (rc0 == 0 and tsv_ids(raw0) == (HEADER, []), f"nenhum: rc={rc0}")])


def c_create(d):
    with Fake("clickup") as f:
        rc, out, _, err = run(d, "clickup", f, "item.create", "--title", "Nova", "--description", "corpo",
                              "--assignee", "ana@example.com", "--requester", "bia@example.com")
        posts = f.calls("POST", "list/L1/task")
        puts = f.calls("PUT")
    b = posts[0]["body"] if posts else {}
    return bad([(rc == 0, f"rc={rc} {err[:120]}"), (b.get("assignees") == [11], f"assignees {b.get('assignees')}"),
                (b.get("markdown_content") == "Solicitante: bia <bia@example.com>\n\ncorpo\n\n" + GATE_FOOTER, f"descrição {b.get('markdown_content')!r}"),
                (puts and puts[0]["body"] == {"watchers": {"add": [12], "rem": []}}, "solicitante não virou seguidor"),
                (out and out.get("watcher_applied") is True, f"watcher_applied {out and out.get('watcher_applied')}")])


def c_create_watch_refused(d):
    with Fake("clickup") as f:
        f.store["refuse_watch"] = True
        rc, out, _, err = run(d, "clickup", f, "item.create", "--title", "Nova", "--assignee", "me", "--requester", "bia@example.com")
    return bad([(rc == 0 and out and out.get("watcher_applied") is False, f"rc={rc} {out and out.get('watcher_applied')}"),
                ("não virou seguidor" in err, f"sem aviso: {err[:120]}")])


def c_guard_unreadable(d):
    return _unreadable(d, "clickup", lambda f: f.calls("POST", "list/"))


def c_create_blind(d):
    with Fake("clickup") as f:
        f.store["blind"] = True
        rc, out, _, err = run(d, "clickup", f, "item.create", "--title", "Nova", "--assignee", "ana@example.com",
                              "--requester", "bia@example.com")
        posts = f.calls("POST", "list/")
    return bad([(rc == 0 and out and out.get("id") == "k0000001" and out.get("url") == "https://app.example/t/k0000001",
                 f"id e url: rc={rc} {out and out.get('id')} {err[:160]}"),
                (out and out.get("verified") is False, f"verified {out and out.get('verified')}"),
                ("não repita" in err and "k0000001" in err, f"sem o aviso: {err[:160]}"), (len(posts) == 1, f"{len(posts)} POSTs")])


def c_create_tag_lost(d):
    with Fake("clickup") as f:       # o falso não conhece a rota de tag: 404 depois de a task nascer
        rc, _, _, err = run(d, "clickup", f, "item.create", "--title", "Nova", "--assignee", "me", "--tags", "x")
    return bad([(rc == 1, f"rc={rc}"), ("https://app.example/t/k0000001" in err and "não repita" in err, f"não diz que a task existe: {err[-200:]}")])


def c_guard_file(d):
    with Fake("clickup") as f:
        rc, _, _, err = run(d, "clickup", f, "item.create", "--title", "X", env_extra=_guard_file())
        n = len(f.store["log"])
    return "" if rc == 2 and n == 0 else f"guarda lida da configuração do repo: rc={rc} requisições={n} {err[:100]}"


def c_create_bad_person(d):
    with Fake("clickup") as f:
        rc, _, _, err = run(d, "clickup", f, "item.create", "--title", "X", "--assignee", "ninguem@example.com")
        posts = f.calls("POST")
    return "" if rc == 1 and not posts else f"pessoa inexistente: rc={rc} POSTs={len(posts)} {err[:100]}"


def c_unassigned_incomplete(d):
    with Fake("clickup") as f:
        f.store["paged"] = True
        rc, _, raw, err = run(d, "clickup", f, "assignee.unassigned", env_extra={"TM_CLICKUP_SEARCH_MAX_PAGES": "1"})
        rc2, _, raw2, _ = run(d, "clickup", f, "assignee.unassigned")
    return bad([(rc == 1 and "incompleta" in err, f"parou no teto sem achado: rc={rc} {raw[:60]!r} {err[:80]}"),
                (rc2 == 3 and tsv_ids(raw2)[1] == ["t0000003", "t0000004"], f"lendo tudo: rc={rc2}")])


def c_list(d):
    with Fake("clickup") as f:
        rc1, out1, _, e1 = run(d, "clickup", f, "assignee.list", "t0000003")
        rc2, out2, _, e2 = run(d, "clickup", f, "assignee.list")
    return bad([(rc1 == 0 and out1 and out1["requester"] == "bia <bia@example.com>" and out1["assignee"] is None,
                 f"card: rc={rc1} {out1} {e1[:80]}"),
                (rc2 == 0 and out2 and out2["count"] == 3, f"diretório: rc={rc2} {out2 and out2.get('count')} {e2[:80]}")])


def c_guard_modes(d):
    with Fake("clickup") as f:
        rcw, _, _, ew = run(d, "clickup", f, "item.create", "--title", "Y")
        rci, _, _, _ = run(d, "clickup", f, "item.create", "--title", "Z", env_extra={"TM_ASSIGNEE_GUARD": "talvez"})
    return bad([(rcw == 0 and "sem --assignee" in ew, f"warn: rc={rcw} {ew[:80]}"), (rci == 2, f"inválido rc={rci}")])


def c_guard(d):
    with Fake("clickup") as f:
        rc, _, _, err = run(d, "clickup", f, "item.create", "--title", "X", env_extra={"TM_ASSIGNEE_GUARD": "refuse"})
        n = len(f.store["log"])
    return "" if rc == 2 and n == 0 else f"refuse: rc={rc} requisições={n} {err[:100]}"


# ── casos do kg ─────────────────────────────────────────────────────────────────────────────────────────
def _kg_root():
    return tempfile.mkdtemp(prefix="kg-", dir=SCRATCH)


def _kg_card(root, key):
    sys.path.insert(0, VENDOR)
    import kg_store  # noqa: E402
    import yaml  # noqa: E402
    doc = yaml.safe_load(kg_store.VersionedStore(root).read(f"cards/{key.lower()}.kg.yaml"))
    return next(n for n in doc["nodes"] if n.get("x_task"))["x_task"]


def k_create(d):
    r = _kg_root()
    rc, out, _, err = run(d, "kg", None, "item.create", "--title", "A", "--assignee", "ana@example.com",
                          "--requester", "bia@example.com", kg_root=r)
    if rc != 0:
        return f"rc={rc} {err[:120]}"
    xt = _kg_card(r, out["identifier"])
    return bad([(xt.get("assignee") == "ana@example.com", f"assignee gravado {xt.get('assignee')}"),
                (xt.get("requester") == "bia@example.com", f"requester gravado {xt.get('requester')}"),
                (xt.get("watchers") == ["bia@example.com"], f"watchers {xt.get('watchers')}")])


def k_set(d):
    r = _kg_root()
    run(d, "kg", None, "item.create", "--title", "A", "--assignee", "ana@example.com", kg_root=r)
    rc1, o1, _, e1 = run(d, "kg", None, "assignee.set", "KG-1", "ana@example.com", kg_root=r)
    rc2, _, _, e2 = run(d, "kg", None, "assignee.set", "KG-1", "--clear", kg_root=r)
    xt = _kg_card(r, "KG-1")
    return bad([(rc1 == 0 and o1 and o1.get("unchanged") is True and o1.get("issue") == "KG-1"
                 and (o1.get("assignee") or {}).get("email") == "ana@example.com" and "watchers" in o1, f"unchanged rc={rc1} {o1} {e1[:80]}"),
                (rc2 == 0 and "assignee" not in xt, f"--clear rc={rc2} gravado {xt.get('assignee')} {e2[:80]}")])


def k_watcher(d):
    r = _kg_root()
    run(d, "kg", None, "item.create", "--title", "A", "--assignee", "x", kg_root=r)
    run(d, "kg", None, "watcher.add", "KG-1", "bia@example.com", kg_root=r)
    rc, out, _, err = run(d, "kg", None, "watcher.add", "KG-1", "bia@example.com", kg_root=r)
    xt = _kg_card(r, "KG-1")
    return bad([(rc == 0 and out and out.get("unchanged") is True, f"rc={rc} {err[:80]}"),
                (xt.get("watchers") == ["bia@example.com"], f"watchers {xt.get('watchers')}")])


def k_unassigned(d):
    r = _kg_root()
    run(d, "kg", None, "item.create", "--title", "A", "--assignee", "ana", kg_root=r)
    run(d, "kg", None, "item.create", "--title", "B", kg_root=r)
    run(d, "kg", None, "item.create", "--title", "C", "--state", "Done", kg_root=r)
    rc, _, raw, err = run(d, "kg", None, "assignee.unassigned", kg_root=r)
    run(d, "kg", None, "assignee.set", "KG-2", "bia", kg_root=r)
    rc0, _, raw0, _ = run(d, "kg", None, "assignee.unassigned", kg_root=r)
    head, ids = tsv_ids(raw)
    return bad([(rc == 3 and head == HEADER and ids == ["KG-2"], f"achado: rc={rc} {ids} {err[:80]}"),
                (rc0 == 0 and tsv_ids(raw0) == (HEADER, []), f"nenhum: rc={rc0}")])


def k_guard_file(d):
    r = _kg_root()
    rc, _, _, err = run(d, "kg", None, "item.create", "--title", "X", env_extra=_guard_file(), kg_root=r)
    rcl, out, _, _ = run(d, "kg", None, "item.list", kg_root=r)
    return "" if rc == 2 and rcl == 0 and out["count"] == 0 else f"guarda lida da configuração do repo: rc={rc} cards={out and out['count']} {err[:100]}"


def k_guard_modes(d):
    r = _kg_root()
    rcw, _, _, ew = run(d, "kg", None, "item.create", "--title", "Y", kg_root=r)
    rci, _, _, _ = run(d, "kg", None, "item.create", "--title", "Z", env_extra={"TM_ASSIGNEE_GUARD": "talvez"}, kg_root=r)
    return bad([(rcw == 0 and "sem --assignee" in ew, f"warn: rc={rcw} {ew[:80]}"), (rci == 2, f"inválido rc={rci}")])


def k_me(d):
    r = _kg_root()
    rc, _, _, err = run(d, "kg", None, "item.create", "--title", "X", "--assignee", "me", kg_root=r)
    rcl, out, _, _ = run(d, "kg", None, "item.list", kg_root=r)
    return "" if rc == 2 and out and out["count"] == 0 else f"me no kg: rc={rc} cards={out and out['count']} {err[:100]}"


def k_guard_unreadable(d):
    r = _kg_root()
    p = os.path.join(SCRATCH, "ilegivel.conf")
    with open(p, "w", encoding="utf-8") as fh:
        fh.write("TM_ASSIGNEE_GUARD=refuse\n")
    os.chmod(p, 0)
    try:
        if os.access(p, os.R_OK):        # root lê tudo: o caso não se monta, e dizer verde seria mentir
            return ""
        rc, _, _, err = run(d, "kg", None, "item.create", "--title", "X", env_extra={"TM_ENV_FILE": p}, kg_root=r)
    finally:
        os.chmod(p, 0o600)
    rcl, out, _, _ = run(d, "kg", None, "item.list", kg_root=r)
    return "" if rc == 2 and out and out["count"] == 0 else f"configuração ilegível: rc={rc} cards={out and out['count']} {err[:100]}"


def k_guard(d):
    r = _kg_root()
    rc, _, _, err = run(d, "kg", None, "item.create", "--title", "X", env_extra={"TM_ASSIGNEE_GUARD": "refuse"}, kg_root=r)
    rcl, out, _, _ = run(d, "kg", None, "item.list", kg_root=r)
    return "" if rc == 2 and rcl == 0 and out["count"] == 0 else f"refuse: rc={rc} cards={out and out['count']} {err[:100]}"


def caps(d):
    miss = []
    for p in ("linear", "clickup", "kg"):
        q = subprocess.run(["python3", "-I", "-B", os.path.join(d, "adapters", p + ".py"), "--capabilities"],
                           capture_output=True, text=True, env={"PATH": os.environ.get("PATH", ""), "HOME": SCRATCH})
        got = set(q.stdout.split())
        lack = {"assignee.set", "assignee.list", "watcher.add", "assignee.unassigned"} - got
        if q.returncode != 0 or lack:
            miss.append(f"{p}: rc={q.returncode} faltam {sorted(lack)}")
    return "; ".join(miss)


def k_unassigned_origin(d=TM_DIR):
    r = _kg_root()
    env = {"KG_KEY_ORIGIN": "vps"}
    run(d, "kg", None, "item.create", "--title", "A", env_extra=env, kg_root=r)
    rc, _, raw, err = run(d, "kg", None, "assignee.unassigned", env_extra=env, kg_root=r)
    return "" if rc == 3 and "\nKG-vps-1\t" in raw else f"medidor com id de origem: rc={rc} {raw[:100]} {err[-150:]}"


CASES = [
    ("caps", "os 3 executáveis listam os 4 verbos de pessoa em --capabilities (local, sem chave)", caps),
    ("l_set", "linear: assignee.set por e-mail manda assigneeId e relê", l_set),
    ("l_unchanged", "linear: responsável já igual não chama a mutação", l_unchanged),
    ("l_clear", "linear: --clear manda assigneeId null", l_clear),
    ("l_reread", "linear: update que diz sucesso e não aplica sai rc 1 pela releitura", l_reread),
    ("l_ambiguous", "linear: nome que casa 2 usuários sai rc 1 com as opções, sem escrita", l_ambiguous),
    ("l_not_found", "linear: usuário inativo não é achado (rc 1, sem escrita)", l_not_found),
    ("l_watcher", "linear: watcher.add chama issueSubscribe uma vez e a 2ª é unchanged", l_watcher),
    ("l_watcher_refused", "linear: seguidor que não voltou na releitura sai rc 1", l_watcher_refused),
    ("l_list", "linear: assignee.list relê o solicitante do card e lista só ativos", l_list),
    ("l_unassigned", "linear: medidor TSV com cabeçalho, rc 3 com achado, rc 0 sem, json, formato inválido rc 2", l_unassigned),
    ("l_unassigned_incomplete", "linear: paginação cortada sem achado sai rc 1, nunca 0", l_unassigned_incomplete),
    ("l_create", "linear: item.create com assigneeId, linha Solicitante: e o solicitante inscrito", l_create),
    ("l_guard", "linear: refuse rc 2 sem rede, warn avisa, valor inválido rc 2", l_guard),
    ("l_guard_file", "linear: TM_ASSIGNEE_GUARD=refuse lido da configuração do repo recusa sem rede", l_guard_file),
    ("l_guard_unreadable", "linear: configuração ilegível não derruba a criação simples; pessoa e guarda pedidas valem", l_guard_unreadable),
    ("l_person_uuid", "linear: pessoa inativa (e-mail ou UUID), inexistente ou ambígua sai rc 1 com o motivo no JSON", l_person_uuid),
    ("l_resolve", "linear: assignee.list --resolve devolve a pessoa única, sem escrever", l_resolve),
    ("l_create_bad_person", "linear: --assignee inexistente sai rc 1 sem criar card", l_create_bad_person),
    ("c_set", "clickup: assignee.set substitui por assignees {add, rem} e relê", c_set),
    ("c_delta", "clickup: assignee.set --add e --remove mudam só os citados e relêem", c_delta),
    ("c_delta_unchanged", "clickup: --add de quem já está e --remove de quem não está não fazem PUT", c_delta_unchanged),
    ("c_delta_usage", "clickup: --add misturado com pessoa solta ou --clear, sem valor, ou a mesma pessoa nos dois: rc 2", c_delta_usage),
    ("c_delta_repeat", "clickup: --add e --remove repetidos valem para cada pessoa", c_delta_repeat),
    ("c_delta_race", "clickup: citado que outra pessoa mudou entre a leitura e o PUT sai rc 1, nunca verified", c_delta_race),
    ("c_delta_ignored", "clickup: --add ou --remove que o PUT aceita e não aplica sai rc 1", c_delta_ignored),
    ("c_unchanged", "clickup: me já responsável não faz PUT", c_unchanged),
    ("c_ambiguous", "clickup: username que casa 2 membros sai rc 1, sem PUT", c_ambiguous),
    ("c_watcher", "clickup: watcher.add por watchers {add, rem} e relê", c_watcher),
    ("c_watcher_refused", "clickup: seguidor aceito e não aplicado sai rc 1 (a recusa do hub)", c_watcher_refused),
    ("c_unassigned", "clickup: medidor com filtro local, TSV, rc 3 e rc 0", c_unassigned),
    ("c_create", "clickup: assignees no POST, sem watchers no create, solicitante por PUT depois", c_create),
    ("c_create_refused", "clickup: seguidor recusado no create não desfaz a task: watcher_applied false e aviso", c_create_watch_refused),
    ("c_guard", "clickup: refuse rc 2 sem rede", c_guard),
    ("c_list", "clickup: assignee.list relê o solicitante da descrição e lista os membros", c_list),
    ("c_guard_modes", "clickup: warn avisa e cria; valor inválido rc 2", c_guard_modes),
    ("c_guard_file", "clickup: TM_ASSIGNEE_GUARD=refuse lido da configuração do repo recusa sem rede", c_guard_file),
    ("c_guard_unreadable", "clickup: configuração ilegível não derruba a criação simples; pessoa e guarda pedidas valem", c_guard_unreadable),
    ("c_create_blind", "clickup: releitura 502 depois do POST devolve id e url, verified false e «não repita»", c_create_blind),
    ("c_create_tag_lost", "clickup: tag que falha depois do POST diz que a task existe", c_create_tag_lost),
    ("c_create_bad_person", "clickup: --assignee inexistente sai rc 1 sem criar task", c_create_bad_person),
    ("c_unassigned_incomplete", "clickup: medidor que parou no teto de páginas sem achado sai rc 1, nunca 0", c_unassigned_incomplete),
    ("k_create", "kg: item.create grava assignee, requester e o solicitante como seguidor (lido por fora)", k_create),
    ("k_set", "kg: assignee.set igual é unchanged; --clear remove o campo", k_set),
    ("k_watcher", "kg: watcher.add é idempotente", k_watcher),
    ("k_unassigned", "kg: medidor ignora atribuído e fechado; rc 3 e rc 0", k_unassigned),
    ("k_unassigned_origin", "kg: medidor lê o id com origem, KG-vps-1 (KG-62)", k_unassigned_origin),
    ("k_guard", "kg: refuse rc 2 sem gravar card", k_guard),
    ("k_guard_modes", "kg: warn avisa e cria; valor inválido rc 2", k_guard_modes),
    ("k_me", "kg: `me` sai rc 2 sem gravar (o armazém não tem dono de chave)", k_me),
    ("k_guard_unreadable", "kg: configuração ilegível sai rc 2 sem gravar (a guarda não falha aberta)", k_guard_unreadable),
    ("k_guard_file", "kg: TM_ASSIGNEE_GUARD=refuse lido da configuração do repo (env-check --get) recusa sem gravar", k_guard_file),
]

# (arquivo, trecho, troca, caso): cada mutante reverte UMA cura na cópia e EXIGE o FAIL do caso.
MUTANTS = [
    ("linear.py", '        inp["assigneeId"] = assignee_id', '        pass', "l_create"),
    ("linear.py", '        description = _with_requester_line(description, requester)', '        pass', "l_create"),
    ("linear.py", '    if (iss.get("assignee") or {}).get("id") == want:\n        return {**_people_of(iss), "unchanged": True}', '', "l_unchanged"),
    ("linear.py", 'lambda i: (i.get("assignee") or {}).get("id") == want,', 'lambda i: True,', "l_reread"),
    ("linear.py", '    if len(active) == 1:\n        return active[0]', '    if active:\n        return active[0]', "l_ambiguous"),
    ("linear.py", '    active = [n for n in nodes if n.get("active", True)]', '    active = nodes', "l_not_found"),
    ("linear.py", 'lambda i: any(n["id"] == person["id"] for n in i["subscribers"]["nodes"]),', 'lambda i: True,', "l_watcher_refused"),
    ("linear.py", '    if any(n["id"] == person["id"] for n in iss["subscribers"]["nodes"]):\n        return {**_people_of(iss), "unchanged": True}', '', "l_watcher"),
    ("linear.py", '    flt = {"assignee": {"null": True}, "state": {"type": state}}', '    flt = {"state": {"type": state}}', "l_unassigned"),
    ("linear.py", '    raise SystemExit(3 if rows else 0)', '    raise SystemExit(0)', "l_unassigned"),
    ("linear.py", '    if o.get("assignee") or mode == "off":\n        return', '    if True:\n        return', "l_guard"),
    ("linear.py", '            return raw.strip()[len(REQUESTER_PREFIX):].strip() if', '            return None if', "l_list"),
    ("clickup.py", '        body["assignees"] = [o["_assignee_id"]]', '        pass', "c_create"),
    ("clickup.py", '        o["description"] = _with_requester_line(o.get("description"), requester)', '        pass', "c_create"),
    ("clickup.py", '"rem": [i for i in cur if i not in want]}})', '"rem": []}})', "c_set"),
    ("clickup.py", '{"assignees": {"add": add, "rem": rem}}', '{"assignees": {"add": add, "rem": [p for p in cur if p not in add]}}', "c_delta"),
    ("clickup.py", '{"assignees": {"add": add, "rem": rem}}', '{"assignees": {"add": add, "rem": []}}', "c_delta"),
    ("clickup.py", '    if not add and not rem:\n        return {**_people_of(t), "unchanged": True}', '', "c_delta_unchanged"),
    ("clickup.py", '    if set(add) & set(rem):', '    if False:', "c_delta_usage"),
    ("clickup.py", '    if len(pos) != 1:\n        raise TmError(usage, 2)', '', "c_delta_usage"),
    ("clickup.py", 'if want_add - set(got) or want_rem & set(got):', 'if want_rem & set(got):', "c_delta_ignored"),
    ("clickup.py", 'if want_add - set(got) or want_rem & set(got):', 'if want_add - set(got):', "c_delta_ignored"),
    ("clickup.py", 'if want_add - set(got) or want_rem & set(got):', 'if set(add) - set(got) or want_rem & set(got):', "c_delta_race"),
    ("clickup.py", 'if want_add - set(got) or want_rem & set(got):', 'if want_add - set(got) or set(rem) & set(got):', "c_delta_race"),
    ("clickup.py", '            raw[k[2:]].append(v)', '            raw[k[2:]] = [v]', "c_delta_repeat"),
    ("clickup.py", '    if sorted(cur) == want:\n        return {**_people_of(t), "unchanged": True}', '', "c_unchanged"),
    ("clickup.py", '    if len(hit) == 1:', '    if hit:', "c_ambiguous"),
    ("clickup.py", '    if person["id"] not in _ids(after.get("watchers")):', '    if False:', "c_watcher_refused"),
    ("clickup.py", '    _put(task_id, {"watchers": {"add": [person["id"]], "rem": []}})', '    _put(task_id, {"watchers": {"add": [person["id"]]}})', "c_watcher"),
    ("clickup.py", '            if t.get("assignees"):\n                continue', '            if False:\n                continue', "c_unassigned"),
    ("clickup.py", '    raise SystemExit(3 if rows else 0)', '    raise SystemExit(0)', "c_unassigned"),
    ("clickup.py", '            v["watcher_applied"] = False', '            raise', "c_create_refused"),
    ("clickup.py", '    if o.get("assignee") or mode == "off":\n        return', '    if True:\n        return', "c_guard"),
    ("kg.py", '            xt["assignee"] = o["assignee"]', '            pass', "k_create"),
    ("kg.py", '            xt["requester"] = o["requester"]', '            pass', "k_create"),
    ("kg.py", '                xt.pop("assignee", None)', '                pass', "k_set"),
    ("kg.py", '        if who not in ws:\n            ws.append(who)', '        if True:\n            ws.append(who)', "k_watcher"),
    ("kg.py", '        if xt.get("assignee"):\n            continue', '        if False:\n            continue', "k_unassigned"),
    ("kg.py", 'sorted(all_cards(store()), key=lambda kn: key_num(kn[0])):\n        xt = node["x_task"]\n        stype', 'sorted(all_cards(store()), key=lambda kn: int(kn[0][3:])):\n        xt = node["x_task"]\n        stype', "k_unassigned_origin"),
    ("kg.py", '    raise SystemExit(3 if rows else 0)', '    raise SystemExit(0)', "k_unassigned"),
    ("kg.py", '    if o.get("assignee") or mode == "off":\n        return', '    if True:\n        return', "k_guard"),
    ("kg.py", '        val = r.stdout.strip() if r.returncode == 0 else ""', '        val = ""', "k_guard_file"),
    ("env-check.sh", "|KG_TASKS_ROOT|TM_ASSIGNEE_GUARD|", "|KG_TASKS_ROOT|", "k_guard_file"),
    ("linear.py", '    assignee = _person_as("assignee", o["assignee"]) if o.get("assignee") else None', '    assignee = None', "l_create_bad_person"),
    ("clickup.py", '    assignee = _person(o["assignee"]) if o.get("assignee") else None', '    assignee = None', "c_create_bad_person"),
    ("clickup.py", '    if truncated and not rows:', '    if False:', "c_unassigned_incomplete"),
    ("linear.py", '    if truncated and not nodes:', '    if False:', "l_unassigned_incomplete"),
    ("linear.py", '            _subscribe(iss["id"], iss["identifier"], requester)', '            pass', "l_create"),
    ("clickup.py", '            _add_watcher(v["id"], requester)', '            pass', "c_create"),
    ("kg.py", '            xt["watchers"] = [o["requester"]]', '            pass', "k_create"),
    ("clickup.py", '            return raw.strip()[len(REQUESTER_PREFIX):].strip() if', '            return None if', "c_list"),
    ("kg.py", '    if p.lower() == "me" and os', '    if False and os', "k_me"),
    ("linear.py", '    except Unreadable as e:', '    except ZeroDivisionError as e:', "l_guard_unreadable"),
    ("clickup.py", '    except Unreadable as e:', '    except ZeroDivisionError as e:', "c_guard_unreadable"),
    ("linear.py", '    except OSError as e:\n        raise Unreadable(', '    except ZeroDivisionError as e:\n        raise Unreadable(', "l_guard_unreadable"),
    ("clickup.py", '    except OSError as e:\n        raise Unreadable(', '    except ZeroDivisionError as e:\n        raise Unreadable(', "c_guard_unreadable"),
    ("linear.py", '        if not u.get("active", True):', '        if False:', "l_person_uuid"),
    ("linear.py", '            if not USER_GONE_RE.search(str(e)):', '            if True:', "l_person_uuid"),
    ("linear.py", '            e.extra["role"] = role', '            pass', "l_person_uuid"),
    ("linear.py", '    if "resolve" in o:', '    if False:', "l_resolve"),
    ("clickup.py", '        except LOST_READ as e:\n            v["verified"] = False', '        except ZeroDivisionError as e:\n            v["verified"] = False', "c_create_blind"),
    ("clickup.py", '    except LOST_READ as e:\n        raise TmError(f"a task', '    except ZeroDivisionError as e:\n        raise TmError(f"a task', "c_create_tag_lost"),
    ("kg.py", '        if r.returncode == 4:', '        if False:', "k_guard_unreadable"),
]


def copy_tree(dst):
    """O layout do repo: o kg.py acha o vendor por parents[3]."""
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    # o portão do item.create, o nó do card e a queda por cota moram ao lado do tm.sh e entram no caminho de toda criação
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "card-node.py", "quota-fallback.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    for p in ("linear", "clickup", "kg"):
        for ext in (".py", ".capabilities.tsv"):
            shutil.copy2(os.path.join(TM_DIR, "adapters", p + ext), os.path.join(tm, "adapters", p + ext))
    os.makedirs(os.path.join(dst, ".claude", "utils", "kg"))
    shutil.copy2(os.path.join(ROOT, ".claude", "utils", "kg", "yaml_text.py"), os.path.join(dst, ".claude", "utils", "kg"))
    os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
    os.symlink(VENDOR, os.path.join(dst, "vendor", "kg-ssot", "tools"))
    return tm


def main():
    fails, oks, killed, clean_bad = [], 0, 0, []
    by_id = {c[0]: c for c in CASES}
    try:
        for cid, desc, fn in CASES:
            why = fn(TM_DIR)
            if why:
                fails.append(f"({cid}) {desc}: {why}")
            else:
                oks += 1
                print(f"ok   ({cid}) {desc}")
        cp = copy_tree(os.path.join(SCRATCH, "copy"))
        targets = sorted({m[3] for m in MUTANTS})
        clean_bad = [f"({c}) {w}" for c in targets for w in [by_id[c][2](cp)] if w]
        if clean_bad:
            fails.append("cópia limpa NÃO ficou verde no arranjo dos mutantes; nenhum mutante conta: " + "; ".join(clean_bad))
        else:
            print(f"ok   cópia limpa verde nos {len(targets)} casos-alvo dos mutantes")
        for fname, old, new, want in MUTANTS:
            rel = fname if fname == "env-check.sh" else os.path.join("adapters", fname)
            path = os.path.join(cp, rel)
            src = open(os.path.join(TM_DIR, rel), encoding="utf-8").read()
            if src.count(old) != 1:
                fails.append(f"mutante não aplicou em {fname} (âncora {src.count(old)}×): {old[:60]!r} → ({want})")
                continue
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(old, new))
            why = by_id[want][2](cp)
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src)
            if clean_bad:
                continue
            if why:
                killed += 1
                print(f"ok   mutante morde → ({want}) reprova [{fname}: {' '.join(old.split())[:50]}]: {' '.join(why.split())[:90]}")
            else:
                fails.append(f"mutante NÃO morde: ({want}) segue verde com a cura revertida em {fname}: {' '.join(old.split())[:70]}")
    finally:
        shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print("\nFALHA (%d):\n- %s" % (len(fails), "\n- ".join(fails)))
    print(f"\ntask-manager-people-bench: {oks}/{len(CASES)} caso(s) verdes; {killed}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'verde' if not clean_bad else 'VERMELHA'}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
