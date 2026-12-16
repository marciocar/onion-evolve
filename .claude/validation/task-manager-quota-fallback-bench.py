#!/usr/bin/env python3
"""Bancada OFFLINE da queda local por cota e do `tm.sh sync` (SAC-1294).

Roda pela família run_task_manager_quota_fallback_selftests do lint-selftest.sh. Nada sai da máquina: o Linear é um
GraphQL FALSO em loopback (costura TM_LINEAR_ENDPOINT, que o executável só aceita em 127.0.0.1), com estado: um teto de
issues ativas que recusa com «usage limit exceeded», id repetido recusado e mãe conferida. O armazém local e o recibo da
busca vão para um XDG_STATE_HOME temporário. Os casos passam pelo tm.sh, linear.py, kg.py e portão de verdade.

O que NÃO prova: que o Linear real recusa o id repetido (o schema público documenta o IssueCreateInput.id e o
CommentCreateInput.id; a recusa não foi medida ao vivo) nem a forma HTTP exata da recusa por cota além da medida
(«GraphQL errors: usage limit exceeded»).

Três partes, no molde das bancadas do task manager: CASOS; CÓPIA LIMPA verde nos casos-alvo; MUTANTES, cada um reverte
UMA cura e exige que o caso dela reprove. `--demo` imprime uma execução de ponta a ponta e sai.
Saída: `ok   …` por verde, `FALHA (n):` com `- …`; última linha com as contagens; rc 0 ou 1.
"""
import concurrent.futures
import http.server
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time

ARGS = [a for a in sys.argv[1:] if a != "--demo"]
ROOT = os.path.abspath(ARGS[0] if ARGS else subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True,
                                                          text=True).stdout.strip() or os.getcwd())
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
SCRATCH = tempfile.mkdtemp(prefix="tm-quota-fallback-bench-")
TEAM = {"id": "00000000-0000-4000-8000-00000000000a", "key": "SAC", "name": "Sac"}
AT = "2026-12-16T00:00:00.000Z"


class Linear:
    """Estado do Linear falso. cap = issues que cabem. mode: None | rate | auth | quota400 | dropissue | dropcomment |
    quotacomment | noupdate (dropX cria e derruba a conexão uma vez, como uma queda entre criar e marcar; noupdate recusa
    o issueUpdate)."""

    def __init__(self, cap=1):
        self.cap, self.mode = cap, None
        self.hold_s = 0      # segura o próximo issueCreate antes de criar: sobrepõe dois syncs de forma determinística
        self.quota_msg, self.rate_msg = "usage limit exceeded", "Rate limit exceeded"
        self.issues, self.comments = [], []
        self.create("11111111-1111-4111-8111-111111111111", {"title": "Card que já existia", "description": ""})

    def create(self, uid, inp):
        n = len(self.issues) + 1
        row = {"id": uid, "identifier": f"SAC-{n}", "title": inp["title"], "description": inp.get("description"),
               "url": f"https://app.example/SAC-{n}", "priority": inp.get("priority", 0), "createdAt": AT, "updatedAt": AT,
               "state": {"id": "s", "name": "Backlog", "type": "backlog"}, "team": TEAM, "project": None,
               "parent_id": inp.get("parentId")}
        if inp.get("stateId") == "s-done":
            row["state"] = {"id": "s-done", "name": "Done", "type": "completed"}
        self.issues.append(row)
        return row

    def find(self, ident):
        return next((r for r in self.issues if ident in (r["id"], r["identifier"])), None)

    def view(self, row):
        conn = {"pageInfo": {"hasNextPage": False, "endCursor": None}}
        par = self.find(row["parent_id"]) if row["parent_id"] else None
        return {**row, "parent": par and {k: par[k] for k in ("id", "identifier", "title")},
                "children": {"nodes": [r for r in self.issues if r["parent_id"] == row["id"]], **conn},
                "comments": {"nodes": [c for c in self.comments if c["issueId"] == row["id"]], **conn},
                "history": {"nodes": [], **conn}, "attachments": {"nodes": [], **conn}}


def make_handler(lin):
    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def out(self, obj, code=200):
            raw = json.dumps(obj).encode()
            self.send_response(code)
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def err(self, msg, code=200):
            self.out({"errors": [{"message": msg}]}, code)

        def do_POST(self):
            req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            q, v = req["query"], req.get("variables") or {}
            if lin.mode == "auth":
                return self.err("Authentication required, not authenticated", 401)
            if "issueCreate(" in q or "commentCreate(" in q:
                inp, is_issue = v["in"], "issueCreate(" in q
                hold, lin.hold_s = (lin.hold_s, 0) if is_issue else (0, lin.hold_s)
                time.sleep(hold)
                if lin.mode == "rate":
                    return self.err(lin.rate_msg, 400)
                full = len(lin.issues) >= lin.cap
                if (is_issue and full) or (not is_issue and lin.mode == "quotacomment"):
                    return self.err(lin.quota_msg, 400 if lin.mode == "quota400" else 200)
                uid = inp.get("id") or f"gerado-{len(lin.issues)}-{len(lin.comments)}"
                if any(r["id"] == uid for r in lin.issues + lin.comments):
                    return self.err("Entity with this id already exists")
                if is_issue:
                    if inp.get("parentId") and not lin.find(inp["parentId"]):
                        return self.err("Entity not found: Issue")
                    data = {"issueCreate": {"success": True, "issue": lin.view(lin.create(uid, inp))}}
                else:
                    c = {"id": uid, "body": inp["body"], "createdAt": AT, "issueId": inp["issueId"], "url": ""}
                    lin.comments.append(c)
                    data = {"commentCreate": {"success": True, "comment": c}}
                if lin.mode == ("dropissue" if is_issue else "dropcomment"):
                    lin.mode = None
                    self.close_connection = True      # criou lá, e a resposta nunca chega
                    return None
                return self.out({"data": data})
            if "issueUpdate(" in q:
                row = lin.find(v["id"])
                if row is None or lin.mode == "noupdate":
                    return self.err("Entity not found: Issue" if row is None else "Internal server error")
                row.update({k: v["in"][k] for k in ("title", "description") if k in v["in"]})
                if "stateId" in v["in"]:
                    done = v["in"]["stateId"] == "s-done"
                    row["state"] = {"id": v["in"]["stateId"], "name": "Done" if done else "Backlog",
                                    "type": "completed" if done else "backlog"}
                return self.out({"data": {"issueUpdate": {"success": True, "issue": lin.view(row)}}})
            if "workflowStates(" in q:
                return self.out({"data": {"workflowStates": {"nodes": [{"id": "s", "name": "Backlog", "type": "backlog"},
                                                                       {"id": "s-done", "name": "Done", "type": "completed"}]}}})
            if "issue(id" in q:
                row = lin.find(v["id"])
                return self.out({"data": {"issue": lin.view(row)}}) if row else self.err("Entity not found: Issue")
            if "issues(" in q:
                term = v["f"]["title"]["containsIgnoreCase"].lower()
                return self.out({"data": {"issues": {"nodes": [lin.view(r) for r in lin.issues if term in r["title"].lower()]}}})
            if "teams(" in q:
                return self.out({"data": {"teams": {"nodes": [TEAM]}}})
            return self.err("consulta desconhecida da bancada")
    return Handler


def build_tree(dst):
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "quota-fallback.py", "adapters/linear.py", "adapters/kg.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
    os.symlink(os.path.join(ROOT, "vendor", "kg-ssot", "tools"), os.path.join(dst, "vendor", "kg-ssot", "tools"))
    os.symlink(os.path.join(ROOT, ".claude", "validation"), os.path.join(dst, ".claude", "validation"))
    return tm


class World:
    def __init__(self, tm=None, cap=1):
        self.tm, self.lin = tm or TM_DIR, Linear(cap)
        base = tempfile.mkdtemp(dir=SCRATCH)
        self.state, self.repo = os.path.join(base, "state"), os.path.join(base, "repo")
        os.makedirs(self.repo)
        subprocess.run(["git", "init", "-q", self.repo], check=True)
        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.lin))
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        self.port = self.srv.server_address[1]

    def run(self, *args, stdin=None, port=None, cwd=None):
        env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS", "ONION_KG"))}
        env.update({"TASK_MANAGER_PROVIDER": "linear", "TM_ENV_FILE": os.path.join(self.repo, "nao-existe.env"),
                    "LINEAR_API_KEY": "lin_fake_bench", "LC_ALL": "C.UTF-8", "XDG_STATE_HOME": self.state,
                    "TM_LINEAR_ENDPOINT": f"http://127.0.0.1:{port or self.port}/graphql"})
        p = subprocess.run(["bash", os.path.join(self.tm, "tm.sh"), *args], capture_output=True, text=True, env=env,
                           timeout=120, cwd=cwd or self.repo, input=stdin)
        try:
            out = json.loads(p.stdout)
        except ValueError:
            out = {}
        return p.returncode, out, p.stderr.strip()

    def new(self, title, *extra):
        return self.run("item.create", "--title", title, "--related", "SAC-1", *extra)

    def root(self):
        base = os.path.join(self.state, "onion", "tm-local")
        return os.path.join(base, os.listdir(base)[0]) if os.path.isdir(base) else None

    def titles(self):
        return [r["title"] for r in self.lin.issues]


def need(cond, msg):
    if not cond:
        raise AssertionError(msg)


# ── casos ────────────────────────────────────────────────────────────────────
def c_local(tm=None):
    w = World(tm)
    for mode in (None, "quota400"):
        w.lin.mode = mode
        rc, out, err = w.new("Zebra xilofone", "--description", "corpo", "--priority", "high")
        need(rc == 0 and out.get("pending_sync") and re.match(r"KG-\d+$", out.get("identifier", "")), f"rc {rc}, {out}, {err[:200]}")
        need("gravado local, aguardando sync" in err and out["priority"] == 2, f"sem o aviso ou a prioridade: {err[:200]}")
        need(out["description"].startswith("corpo") and "SAC-1" in out["description"], "o corpo ou os relacionados se perderam")
    w.lin.quota_msg = "Usage limit exceeded: upgrade your plan"
    rc, out, err = w.new("Zebra com texto a mais")
    need(rc == 0 and out.get("pending_sync"), f"a cota com texto a mais não foi reconhecida: rc {rc} {err[:200]}")
    need(len(w.lin.issues) == 1, "criou no remoto cheio")
    need(os.stat(w.root()).st_mode & 0o777 == 0o700, "a pasta local não é 0700")
    need(not w.root().startswith(w.repo), "o armazém local ficou dentro do repo")


def c_subtask(tm=None):
    w = World(tm)
    rc, out, err = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha")
    need(rc == 0 and out.get("pending_sync"), f"rc {rc}: {err[:200]}")
    rc, card, err = w.run("item.read", "SAC-1")
    subs = card.get("hierarchy", {}).get("subtasks", [])
    need(rc == 0 and [s["identifier"] for s in subs] == [out["identifier"]] and subs[0]["local"], f"a mãe não mostra a filha local: {subs}")
    rc, _, err = w.run("status.transition", out["identifier"], "Done")
    need(rc == 0, f"o card local não transiciona: {err[:200]}")
    w.lin.cap = 9
    rc, _, err = w.run("sync")
    made = w.lin.issues[-1]
    need(rc == 0 and made["parent_id"] == w.lin.issues[0]["id"] and made["state"]["name"] == "Done", f"rc {rc}, mãe ou estado: {made} {err[:200]}")


def c_other_errors(tm=None):
    w = World(tm)
    for mode in ("rate", "auth"):
        w.lin.mode = mode
        rc, out, _ = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha")
        need(rc == 1 and not out.get("pending_sync"), f"erro {mode} caiu para o local: rc {rc} {out}")
        rc, out, _ = w.run("comment.add", "SAC-1", "oi")
        need(rc == 1 and not out.get("pending_sync"), f"comentário com erro {mode} caiu para o local: rc {rc} {out}")
    w.lin.mode = "rate"
    for w.lin.rate_msg in ("API usage limit exceeded", "File size limit exceeded"):
        rc, out, _ = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha")
        need(rc == 1 and not out.get("pending_sync"), f"«{w.lin.rate_msg}» caiu para o local: rc {rc} {out}")
    w.lin.mode = None
    rc, out, _ = w.run("comment.add", "SAC-1", "oi", port=1)
    need(rc == 1 and not out.get("pending_sync"), f"rede fora caiu para o local: rc {rc} {out}")
    rc, out, _ = w.run("comment.add", "SAC-1", "--opcao-errada", "x")
    need(rc == 2 and not out, f"erro de uso: rc {rc} {out}")
    need(w.root() is None, "um erro que não é de cota criou o armazém local")


def c_sync(tm=None):
    w = World(tm)
    _, mae, _ = w.new("Mãe local", "--team", "SAC")
    _, filha, _ = w.run("hierarchy.subtask_create", mae["identifier"], "--title", "Filha local")
    w.run("item.create", "--title", "Parente local", "--related", mae["identifier"])
    rc, _, err = w.run("comment.add", filha["identifier"], "nota da filha")
    need(rc == 0, err[:200])
    w.lin.cap = 9
    rc, out, err = w.run("sync")
    need(rc == 0 and len(out["synced"]) == 3 and out["comments_sent"] == 1 and out["pending"] == [], f"rc {rc} {out} {err[:200]}")
    by = {r["title"]: r for r in w.lin.issues}
    need(by["Filha local"]["parent_id"] == by["Mãe local"]["id"], "a filha subiu sem a mãe")
    need(by["Mãe local"]["identifier"] in by["Parente local"]["description"] and "KG-" not in by["Parente local"]["description"],
         f"o relacionado ficou com o id local: {by['Parente local']['description']!r}")
    need(w.lin.comments[0]["issueId"] == by["Filha local"]["id"], "o comentário foi para outro card")
    rc, card, _ = w.run("item.read", mae["identifier"])
    need(rc == 0 and card["identifier"] == by["Mãe local"]["identifier"], "o id local enviado não leva ao card remoto")


def c_rerun(tm=None):
    w = World(tm)
    w.new("Card único")
    w.lin.mode = "quotacomment"
    w.run("comment.add", "SAC-1", "nota única")
    w.lin.cap, w.lin.mode = 9, None
    for _ in range(2):
        rc, out, err = w.run("sync")
        need(rc == 0 and out["pending"] == [], f"rc {rc} {out} {err[:200]}")
    need(w.titles().count("Card único") == 1 and len(w.lin.comments) == 1, f"duplicou: {w.titles()} {len(w.lin.comments)}")


def c_crash(tm=None):
    w = World(tm)
    _, card, _ = w.new("Card da queda")
    w.run("comment.add", card["identifier"], "nota da queda")
    w.run("comment.add", card["identifier"], "segunda nota")
    w.lin.cap = 9
    for mode in ("dropissue", "dropcomment"):
        w.lin.mode = mode
        rc, out, _ = w.run("sync")
        need(rc == 1 and out["pending"] == [card["identifier"]], f"a queda ({mode}) não ficou pendente: rc {rc} {out}")
    rc, out, err = w.run("sync")
    need(rc == 0 and out["pending"] == [], f"depois da queda: rc {rc} {out} {err[:200]}")
    rc, _, err = w.run("comment.add", card["identifier"], "nota direta")
    need(rc == 0, err[:200])
    need(w.titles().count("Card da queda") == 1 and [c["body"] for c in w.lin.comments] ==
         ["nota da queda", "segunda nota", "nota direta"], f"duplicou ou perdeu: {w.titles()} {w.lin.comments}")


def c_sync_full(tm=None):
    w = World(tm)
    ids = [w.new(f"Card {n}")[1]["identifier"] for n in ("alfa", "beta", "gama")]
    w.lin.cap = 2      # cabe só um
    rc, out, err = w.run("sync")
    need(rc == 3 and out["stopped"] == "quota" and out["pending"] == ids[1:], f"rc {rc} {out} {err[:200]}")
    rc, out, _ = w.run("sync")
    need(rc == 3 and out["pending"] == ids[1:], f"2ª volta sem espaço: rc {rc} {out}")
    w.lin.cap = 9
    rc, out, _ = w.run("sync")
    need(rc == 0 and sorted(w.titles()[1:]) == ["Card alfa", "Card beta", "Card gama"], f"perdeu ou duplicou: {w.titles()}")


def c_comment(tm=None):
    w = World(tm)
    w.lin.mode = "quotacomment"
    body = "linha 1\n--- régua\n"
    rc, out, err = w.run("comment.add", "SAC-1", "-", stdin=body)
    need(rc == 0 and out.get("pending_sync") and out["issue"] == "SAC-1", f"rc {rc} {out} {err[:200]}")
    rc, out, _ = w.run("sync")
    need(rc == 3, f"comentário sem cota no sync tem de sair 3: rc {rc} {out}")
    w.lin.mode = None
    rc, out, _ = w.run("sync")
    need(rc == 0 and out["synced"] == [] and [c["body"] for c in w.lin.comments] == [body], f"rc {rc} {out} {w.lin.comments}")
    need(len(w.lin.issues) == 1, "o card-espelho subiu como issue")
    w.lin.mode = "quotacomment"     # 2º comentário no mesmo card: reusa o espelho, e só ele sobe
    w.run("comment.add", "SAC-1", "segunda")
    w.lin.mode = None
    rc, _, _ = w.run("sync")
    need(rc == 0 and [c["body"] for c in w.lin.comments] == [body, "segunda"], f"2º comentário: rc {rc} {w.lin.comments}")


def c_gate(tm=None):
    w = World(tm)
    rc, out, _ = w.run("item.create", "--title", "Zebra xilofone quântico")
    need(rc == 1 and out.get("gate") == "create-search" and w.root() is None, f"o portão não barrou no provider cheio: rc {rc} {out}")
    rc, card, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    need(rc == 0 and card.get("pending_sync"), f"rc {rc} {err[:200]}")
    rc, out, _ = w.run("item.create", "--title", "Zebra xilofone outra vez", "--no-match", "zebra")
    ids = [c["id"] for c in out.get("candidates", {}).get("task_manager", [])]
    need(rc == 1 and ids == [card["identifier"]], f"o portão não viu o card local pendente: rc {rc} {ids}")


def c_not_recorded(tm=None):
    w = World(tm)
    with open(w.state, "w", encoding="utf-8") as fh:     # um arquivo onde o armazém quer uma pasta
        fh.write("x")
    rc, out, err = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha")
    need(rc == 1 and not out and "NÃO foi gravado" in err, f"sem registro local o rc tem de ser o da recusa: rc {rc} {out} {err[:200]}")


def c_repo_scope(tm=None):
    w = World(tm)
    w.new("Card do repo A")
    other = os.path.join(os.path.dirname(w.repo), "outro")
    subprocess.run(["git", "init", "-q", other], check=True)
    w.lin.cap = 9
    rc, out, _ = w.run("sync", cwd=other)
    need(rc == 0 and out["synced"] == [] and len(w.lin.issues) == 1, f"o sync de outro repo subiu o card deste: {out}")


def c_parallel(tm=None):
    w = World(tm)
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        made = list(pool.map(lambda n: w.run("hierarchy.subtask_create", "SAC-1", "--title", f"Filha {n}"), range(4)))
        need(all(rc == 0 for rc, _, _ in made) and len({o["identifier"] for _, o, _ in made}) == 4, f"criação em paralelo: {made}")
        w.lin.cap, w.lin.hold_s = 9, 4
        done = list(pool.map(lambda _: w.run("sync"), range(3)))
    need(all(rc == 0 for rc, _, _ in done), f"sync em paralelo: {done}")
    need(sorted(w.titles()[1:]) == [f"Filha {n}" for n in range(4)], f"duplicou ou perdeu: {w.titles()}")


def c_edit_after_loss(tm=None):
    w = World(tm)
    _, card, _ = w.new("Título velho", "--description", "corpo velho")
    key = card["identifier"]
    w.lin.cap, w.lin.mode = 9, "dropissue"
    rc, _, _ = w.run("sync")
    need(rc == 1 and len(w.lin.issues) == 2, f"a resposta perdida não deixou o envio incerto: rc {rc}")
    w.run("item.update", key, "--title", "Título NOVO", "--description", "corpo NOVO")
    w.run("status.transition", key, "Done")
    w.lin.mode = "rate"      # a procura falha, o reenvio é recusado: o 1º envio continua sendo a referência
    rc, _, _ = w.run("sync", port=1)
    need(rc == 1, f"sync sem rede saiu rc {rc}")
    w.lin.mode = "noupdate"
    rc, out, _ = w.run("sync")
    need(rc == 1 and out["pending"] == [key], f"a edição não subiu e o card foi dado por enviado: rc {rc} {out}")
    w.lin.mode = None
    rc, out, err = w.run("sync")
    r = w.lin.issues[-1]
    need(rc == 0 and len(w.lin.issues) == 2 and (r["title"], r["description"], r["state"]["name"]) ==
         ("Título NOVO", "corpo NOVO", "Done"), f"a edição local se perdeu: rc {rc} {r['title']!r} {r['state']['name']} {err[:200]}")


def c_edit_during_send(tm=None):
    w = World(tm)
    key = w.new("velho")[1]["identifier"]
    w.lin.cap, w.lin.hold_s = 9, 5
    with concurrent.futures.ThreadPoolExecutor(1) as pool:
        job = pool.submit(w.run, "sync")
        limit = time.monotonic() + 60
        while w.lin.hold_s and time.monotonic() < limit:      # o envio chegou ao provider e está em voo
            time.sleep(0.05)
        need(not w.lin.hold_s, "o sync não chegou a enviar")
        rc, _, err = w.run("item.update", key, "--title", "novo")
        need(rc == 0 and job.result()[0] == 0, f"rc {rc} {job.result()} {err[:200]}")
    need(w.titles()[1:] == ["novo"], f"a edição feita durante o envio se perdeu: {w.titles()}")


def c_delivery_fails(tm=None):
    w = World(tm)
    w.new("um")
    delivery = os.path.join(w.root(), "delivery")
    os.chmod(delivery, 0o500)
    rc, out, err = w.new("dois")
    os.chmod(delivery, 0o700)
    need(rc == 1 and not out and "NÃO foi gravado em lugar nenhum" in err, f"rc {rc} {out} {err[:200]}")
    _, out, _ = w.run("sync", "--dry-run")
    need(out["pending"] == ["KG-1"], f"disse que não gravou e o card está no armazém: {out['pending']}")
    w.new("dois")
    os.mkdir(os.path.join(delivery, "KG-3.json"))      # a entrega não troca de nome DEPOIS de o card entrar
    rc, out, err = w.new("três")
    os.rmdir(os.path.join(delivery, "KG-3.json"))
    need(rc == 0 and out.get("identifier") == "KG-3" and "NÃO foi gravado" not in err and "não repita" in err,
         f"o card entrou e a saída não diz qual: rc {rc} {out} {err[:200]}")
    rc, out, err = w.run("item.read", "KG-3")
    need(rc == 0 and out.get("title") == "três", f"card sem registro de entrega não se lê: rc {rc} {err[:200]}")
    w.lin.cap = 9
    rc, _, err = w.run("sync")
    need(rc == 0 and w.titles()[1:] == ["um", "dois", "três"], f"perdeu ou duplicou: rc {rc} {w.titles()} {err[:200]}")


def c_unreadable_delivery(tm=None):
    w = World(tm)
    w.new("um")
    path = os.path.join(w.root(), "delivery", "KG-1.json")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("{")
    w.lin.cap = 9
    rc, _, err = w.run("sync")
    need(rc != 0 and path in err and len(w.lin.issues) == 1, f"registro ilegível sem o caminho a consertar: rc {rc} {err[:300]}")


CASES = [
    ("local", "cota recusada (HTTP 200 e 400): grava no kg, rc 0, aviso, id local, pasta 0700 fora do repo", c_local),
    ("subtask", "subtarefa de card remoto cai no local, aparece na mãe, e sobe com a mãe e o estado", c_subtask),
    ("other", "limite de requisições, autenticação, rede e uso NÃO caem para o local", c_other_errors),
    ("sync", "o sync sobe mãe, filha, relacionado e comentário, e o id local leva ao remoto", c_sync),
    ("rerun", "re-rodar o sync não duplica card nem comentário", c_rerun),
    ("crash", "queda entre criar e marcar não duplica card nem comentário", c_crash),
    ("full", "sync sem espaço para com rc 3 e nada se perde", c_sync_full),
    ("comment", "comentário recusado por cota (entrada padrão) sobe inteiro, sem criar issue", c_comment),
    ("gate", "o portão de busca vale no caminho local e enxerga os pendentes", c_gate),
    ("unrecorded", "sem conseguir gravar no local, o rc é o da recusa, nunca 0", c_not_recorded),
    ("parallel", "4 criações e 3 syncs ao mesmo tempo: nada se perde, nada duplica", c_parallel),
    ("editloss", "resposta perdida e edição local depois: a edição e o estado sobem antes da marca", c_edit_after_loss),
    ("editsend", "edição feita DURANTE o envio chega ao remoto", c_edit_during_send),
    ("delivery", "entrega que não se grava: a mensagem é verdadeira e repetir não duplica", c_delivery_fails),
    ("unreadable", "registro de entrega ilegível: a mensagem diz o arquivo a consertar", c_unreadable_delivery),
    ("scope", "o sync de um repo não sobe o pendente de outro", c_repo_scope),
]
QF, LI, GA = "quota-fallback.py", "adapters/linear.py", "create-search-gate.py"
MUTANTS = [
    ("sem queda local", QF, '        return json.loads(r.stdout).get("reason") == "quota"', "        return False", "local"),
    ("qualquer erro vira cota", QF,
     '        return json.loads(r.stdout).get("reason") == "quota"\n    except (ValueError, AttributeError):\n        return False',
     "        return True\n    except (ValueError, AttributeError):\n        return False", "other"),
    ("limite de requisições vira cota", LI, 'r"^\\s*usage limit exceeded\\b"', 'r".*limit exceeded"', "other"),
    ("cota só com o texto exato", LI, 'r"^\\s*usage limit exceeded\\b"', 'r"^\\s*usage limit exceeded$"', "local"),
    ("edição perdida na resposta perdida", QF, '            catch_up(local, remote, card, e, made["identifier"])\n', "            pass\n", "editloss"),
    ("estado perdido na resposta perdida", QF, '    if any(s["state"] != now["state"] for s in sent):', "    if False:", "editloss"),
    ("envio incerto esquecido", QF, "sent=[*uncertain, fingerprint(card)])", "sent=[fingerprint(card)])", "editloss"),
    ("edição sem trava", QF, "    with local.lock():      # a mesma trava do sync", "    if True:      # a mesma trava do sync", "editsend"),
    ("entrega só depois do card", QF, "            local.save(\"birth\", {", "            dict({", "delivery"),
    ("card gravado dito não gravado", QF, "        if card is None:\n            return not_recorded", "        if True:\n            return not_recorded", "delivery"),
    ("card sem registro fora do armazém", QF, "            card = self.kg(\"item.read\", key, \"--lean\")", "            return None", "delivery"),
    ("registro ilegível sem caminho", QF, "ilegível: conserte {path} ({e})", "ilegível ({e})", "unreadable"),
    ("cota em HTTP 400 ignorada", LI, '{raw[:500]}", reason=_quota_reason(body_errors))', '{raw[:500]}")', "local"),
    ("sem trava", QF, "fcntl.flock(fh, fcntl.LOCK_EX | fcntl.LOCK_NB)", "pass", "parallel"),
    ("pasta aberta", QF, "        os.chmod(self.root, 0o700)\n", "        os.chmod(self.root, 0o755)\n", "local"),
    ("filha sem mãe no sync", QF, '("--parent", parent_remote),', '("--parent", None),', "sync"),
    ("relacionado com id local", QF, '("--description", swap_refs(local, card.get("description")))',
     '("--description", card.get("description"))', "sync"),
    ("enviado não marcado", QF, 'status="sent", dirty=True)\n    local.save(key, e)', 'status="sent", dirty=False)', "rerun"),
    ("envio sem o uuid", QF, '        args = ["--id", e["uuid"], "--title",', '        args = ["--title",', "crash"),
    ("envio incerto não procurado", QF, "        made = json.loads(r.stdout) if r.returncode == 0 else None",
     "        made = None", "crash"),
    ("comentário incerto não procurado", QF, '        if d["uuid"] not in there:', "        if True:", "crash"),
    ("comentário sempre reenviado", QF, '        if d["status"] == "sent":\n            continue\n', "", "comment"),
    ("cota no sync sai 0", QF, "        return 3\n", "        return 0\n", "full"),
    ("comentário esquecido", QF, '            e["dirty"] = True ', '            e["dirty"] = False ', "comment"),
    ("portão cego aos pendentes", GA, "        tm = search_local(provider, kind, exe, terms) + search_tm(",
     "        tm = search_tm(", "gate"),
    ("rc 0 sem registro", QF, '    return getattr(exc, "rc", 1) if refused is None else refused.returncode', "    return 0", "unrecorded"),
    ("armazém único da máquina", QF, 'f"{slug}-{hashlib.sha256(home.encode()).hexdigest()[:8]}"', '"todos"', "scope"),
    ("mãe não mostra a filha local", QF, "    if not kids:", "    if True:", "subtask"),
]


def verdict(fn, tm=None):
    try:
        fn(tm)
        return ""
    except AssertionError as e:
        return str(e)
    except Exception as e:  # noqa: BLE001 — o caso que estoura é vermelho, nunca some
        return f"exceção {type(e).__name__}: {e}"


def demo():
    w = World()

    def show(*args):
        rc, out, err = w.run(*args)
        keep = {k: out[k] for k in ("identifier", "title", "pending_sync", "issue", "body", "parent", "synced",
                                    "comments_sent", "pending", "stopped", "failed") if k in out}
        print(f"$ tm.sh {' '.join(args)}\n  rc {rc} · {json.dumps(keep, ensure_ascii=False)}\n  stderr: {err}")
    print(f"# Linear falso CHEIO: teto {w.lin.cap}, issues {[r['identifier'] for r in w.lin.issues]}")
    show("item.create", "--title", "Card no teto", "--related", "SAC-1")
    show("hierarchy.subtask_create", "KG-1", "--title", "Subtarefa no teto")
    show("comment.add", "KG-2", "progresso anotado")
    show("sync")
    w.lin.cap = 9
    print("# abriu espaço (teto 9)")
    show("sync")
    show("sync")
    for r in w.lin.issues:
        parent = w.lin.find(r["parent_id"])["identifier"] if r["parent_id"] else None
        notes = [c["body"] for c in w.lin.comments if c["issueId"] == r["id"]]
        print(f"  no remoto: {r['identifier']} «{r['title']}» mãe={parent} comentários={notes}")
    return 0


def main():
    fails, ok, kills = [], 0, 0
    by_key = {k: fn for k, _, fn in CASES}
    for key, desc, fn in CASES:
        msg = verdict(fn)
        if msg:
            fails.append(f"({key}) {desc}: {msg}")
        else:
            ok += 1
            print(f"ok   ({key}) {desc}")
    clean = build_tree(os.path.join(SCRATCH, "clean"))
    clean_bad = [f"({k}) {m}" for k in sorted({m[4] for m in MUTANTS}) if (m := verdict(by_key[k], clean))]
    if clean_bad:
        fails.append("cópia limpa NÃO ficou verde: nenhum mutante conta: " + "; ".join(clean_bad))
    for i, (name, fname, old, new, target) in enumerate([] if clean_bad else MUTANTS):
        mtm = build_tree(os.path.join(SCRATCH, f"mut-{i}"))
        path = os.path.join(mtm, fname)
        with open(path, encoding="utf-8") as fh:
            src = fh.read()
        if src.count(old) != 1:
            fails.append(f"mutante «{name}»: a âncora aparece {src.count(old)}× no {fname} (a cura mudou?)")
            continue
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(src.replace(old, new))
        msg = verdict(by_key[target], mtm)
        if msg:
            kills += 1
            print(f"ok   mutante «{name}» morde ({target}): {' '.join(msg.split())[:110]}")
        else:
            fails.append(f"mutante «{name}» NÃO morde: o caso ({target}) ficou verde")
    if fails:
        print(f"FALHA ({len(fails)}):")
        for f in fails:
            print(f"- {f}")
    print(f"task-manager-quota-fallback-bench: {ok}/{len(CASES)} caso(s) verdes; {kills}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'vermelha' if clean_bad else 'verde'}")
    return 1 if fails else 0


if __name__ == "__main__":
    try:
        RC = demo() if "--demo" in sys.argv[1:] else main()
    finally:
        shutil.rmtree(SCRATCH, ignore_errors=True)
    sys.exit(RC)
