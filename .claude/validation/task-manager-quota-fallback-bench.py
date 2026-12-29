#!/usr/bin/env python3
"""Bancada OFFLINE da queda local por cota e do `tm.sh sync` (SAC-1294).

Roda pela família run_task_manager_quota_fallback_selftests do lint-selftest.sh. Nada sai da máquina: o Linear é um
GraphQL FALSO em loopback (costura TM_LINEAR_ENDPOINT, que o executável só aceita em 127.0.0.1), com estado: um teto de
issues ativas que recusa com «usage limit exceeded», id repetido recusado e mãe conferida. O armazém local e o recibo da
busca vão para um XDG_STATE_HOME temporário. Os casos passam pelo tm.sh, linear.py, kg.py e portão de verdade.

O que NÃO prova: que o Linear real recusa o id repetido (o schema público documenta o IssueCreateInput.id e o
CommentCreateInput.id; a recusa não foi medida ao vivo) nem a forma HTTP exata da recusa por cota além da medida
(«GraphQL errors: usage limit exceeded»).

Três partes, no molde das bancadas do task manager: CASOS, todos numa CÓPIA LIMPA e no python3 real; CONTROLE, os casos-alvo na
mesma cópia e no python3 aquecido, que têm de sair verdes; MUTANTES, no aquecido, cada um reverte UMA cura e exige que o caso dela reprove. `--demo` imprime uma execução de ponta a ponta e sai.
Saída: `ok   …` por verde, `FALHA (n):` com `- …`; última linha com as contagens; rc 0 ou 1.
"""
import ast
import atexit
import concurrent.futures
import contextlib
import gc
import hashlib
import http.server
import io
import importlib.machinery
import importlib.util
import json
import marshal
import os
import pathlib
import re
import select
import shlex
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

ARGS = [a for a in sys.argv[1:] if a != "--demo"]
ROOT = os.path.abspath(ARGS[0] if ARGS else subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True,
                                                          text=True).stdout.strip() or os.getcwd())
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
# a kg-ssot da casa: a vendorizada, ou a própria raiz no repo da kg-ssot, que não a vendoriza (KG-vps-976)
KIT = os.path.join(ROOT, "vendor", "kg-ssot")
if not os.path.isfile(os.path.join(KIT, "tools", "kg_store.py")):
    KIT = ROOT
SCRATCH = tempfile.mkdtemp(prefix="tm-quota-fallback-bench-")
CORES = os.process_cpu_count() or 1 if hasattr(os, "process_cpu_count") else os.cpu_count() or 1
JOBS = max(1, min(CORES, max(4, CORES // 2)))      # 4 na máquina de até 9 núcleos; metade deles na maior (KG-vps-940)
TEAM = {"id": "00000000-0000-4000-8000-00000000000a", "key": "SAC", "name": "Sac"}
AT = "2026-12-16T00:00:00.000Z"
PEOPLE = [{"id": f"u-{n}", "name": n, "displayName": n, "email": f"{n}@example.com", "active": n != "saiu"}
          for n in ("dono", "ana", "bia", "caio", "saiu")]
PEOPLE += [{**PEOPLE[1], "id": f"u-eva{n}", "name": "eva", "displayName": f"eva{n}", "email": f"eva{n}@example.com"} for n in (1, 2)]
RULE = os.path.join("..", "kg", "kgssot_tools.py")      # a regra que acha o kg_store (SAC-1527)


class Linear:
    """Estado do Linear falso. cap = issues que cabem. mode: None | rate | auth | quota400 | dropissue | dropcomment |
    quotacomment | noupdate | nostate (nostate recusa só a troca de estado) (dropX cria e derruba a conexão uma vez, como uma queda entre criar e marcar; noupdate recusa
    o issueUpdate)."""

    def __init__(self, cap=1):
        self.cap, self.mode = cap, None
        self.hold_s = 0      # segura o próximo issueCreate antes de criar: sobrepõe dois syncs de forma determinística
        self.quota_msg, self.rate_msg = "usage limit exceeded", "Rate limit exceeded"
        self.normalize = False      # o provider reescreve o markdown que recebe num issueUpdate: «* x» volta «- x»
        self.issues, self.comments, self.relations = [], [], []
        self.garble, self.rereads, self.reads = None, [], 0   # estrago da resposta do commentCreate e de cada releitura
        self.link_fail = []  # KG-63: as próximas respostas do issueRelationCreate, uma por pedido: pass | 500 | 429 | rate |
        # ratecode (RATELIMITED com outra frase) | ratemsg (só a frase) | limit (recusa que contém «limit») | slow | quota
        self.create("11111111-1111-4111-8111-111111111111", {"title": "Card que já existia", "description": ""})

    def create(self, uid, inp):
        n = len(self.issues) + 1
        row = {"id": uid, "identifier": f"SAC-{n}", "title": inp["title"], "description": inp.get("description"),
               "url": f"https://app.example/SAC-{n}", "priority": inp.get("priority", 0), "createdAt": AT, "updatedAt": AT,
               "state": {"id": "s", "name": "Backlog", "type": "backlog"}, "team": TEAM, "project": None,
               "parent_id": inp.get("parentId"), "subscribers": {"nodes": []},
               "assignee": next((u for u in PEOPLE if u["id"] == inp.get("assigneeId")), None)}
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
                "history": {"nodes": [], **conn}, "attachments": {"nodes": [], **conn},
                "relations": {"nodes": [{"type": x["type"], "relatedIssue": {k: self.find(x["relatedIssueId"])[k] for k in ("id", "identifier")}}
                                        for x in self.relations if x["issueId"] == row["id"]], **conn},
                "inverseRelations": {"nodes": [{"type": x["type"], "issue": {k: self.find(x["issueId"])[k] for k in ("id", "identifier")}}
                                               for x in self.relations if x["relatedIssueId"] == row["id"]], **conn}}


# «Sem rede» dos casos: porta presa por bind() sem listen(), que recusa na hora. A porta 1 nem sempre recusa: no WSL2 em rede
# espelhada ela cala, e cada pedido esperava os 30 s do REQUEST_TIMEOUT do linear.py (medido: 365 s de 564 s da bancada).
_REFUSED = socket.socket()
_REFUSED.bind(("127.0.0.1", 0))
REFUSED_PORT = _REFUSED.getsockname()[1]


def _err(msg, code_http=200, **ext):
    return code_http, json.dumps({"errors": [{"message": msg, **({"extensions": ext} if ext else {})}]}).encode(), None


# As respostas estragadas do SAC-1027, as mesmas no envio e na releitura: (código, corpo, Content-Length declarado)
GARBLED = {"html": (200, b"<html>\n<b>proxy</b>\n</html>", None), "empty": (200, b"", None), "bytes": (200, b"\xff\xfe", None),
           "list": (200, b"[]", None), "shape": (200, b'{"data": {"issue": {"comments": null}}}', None),
           "noid": (200, b'{"data": {"commentCreate": {"success": true}}}', None),
           "cut": (200, b'{"data": {"comm', "omit"), "short": (200, b'{"data": {"comm', "900"), "500cut": (500, b"Internal\n", "900"),
           "502": (502, b"<html>\nbad gateway\n</html>", None), "408": (408, b"timeout", None),
           "internal": (200, b'{"errors": [{"message": "Internal server error"}]}', None),
           # falha interna dita por escrito, com o comentário já gravado: só o tipo decide, nunca o texto
           "timedout": _err("Request timed out"), "ise": _err("Something went wrong", code="INTERNAL_SERVER_ERROR"),
           "lock": _err("Lock timeout", type="lock timeout"), "unexp": _err("Unexpected error", type="internal error"),
           "graphql": _err("Service unavailable", type="graphql error"), "ise400": _err("Bad", 400, code="INTERNAL_SERVER_ERROR"),
           "untyped400": _err("Bad", 400), "ise401": _err("Bad", 401, type="internal error"),
           "mixed": (200, b'{"errors": [{"message": "a", "extensions": {"type": "invalid input"}}, {"message": "b"}]}', None),
           "partial": (200, b'{"data": {"commentCreate": {"success": true}}, "errors": [{"message": "a", "extensions": {"type": "forbidden"}}]}', None),
           "boom": (200, b'{"errors": "boom"}', None), "five": (200, b'{"errors": 5}', None), "zero": (200, b'{"errors": 0}', None),
           "exttext": (200, b'{"errors": [{"message": "x", "extensions": "boom"}]}', None), "strs": (200, b'{"errors": ["boom"]}', None),
           "exttext400": (400, b'{"errors": [{"message": "x", "extensions": "boom"}]}', None), "five400": (400, b'{"errors": 5}', None),
           "cuterr401": (401, b'{"errors": [{"mess', None), "short401": (401, b"Bad", "900"),
           # 4xx que não é da porta (401, 403, 429) e não traz `errors`: não prova que o comentário ficou de fora
           "html400": (400, b"<html>\nnao\n</html>", None), "json400": (400, b'{"error": "Internal server error"}', None),
           "cut400": (400, b'{"err', "omit"), "empty400": (400, b"", None), "typed502": _err("Bad", 502, type="invalid input"),
           "typed408": _err("Bad", 408, type="invalid input"), "contra": _err("Bad", type="invalid input", code="INTERNAL_SERVER_ERROR"),
           "deep": (200, b"[" * 200000, None), "deep400": (400, b"[" * 200000, None)}
# e as recusas claras: não gravam, e o erro sai como veio, sem releitura
REFUSALS = {"no": (200, b'{"data": {"commentCreate": {"success": false}}}', None), "403": (403, b"<html>\nnao\n</html>", None),
            "429": (429, b"", None),
            "401": _err("Authentication required", 401), "typed400": _err("nao", 400, type="invalid input"),
            **{t: _err("nao", type=t) for t in ("invalid input", "User Error", "authentication error", "forbidden", "feature not accessible",
                                                "ratelimited", "usage limit exceeded")}, "ratecode": _err("nao", code="RATELIMITED"),
            "quotaise": _err("usage limit exceeded", code="INTERNAL_SERVER_ERROR")}
GARBLED_SIDE = {"attachstr": (200, b'{"data": {"attachmentCreate": "x"}}', None)}
KEY = "lin_fake_bench"
ECHO = {"echo500": (500, b"x" * 494 + KEY.encode(), None), "echo200": _err("chave " + KEY, type="forbidden"), "echobad": (200, KEY.encode(), None),
        "echoshape": (200, json.dumps({"errors": KEY}).encode(), None), "echoshapecut": (200, json.dumps({"errors": "a" * 292 + KEY}).encode(), None)}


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

        def garbled(self, kind):
            code, raw, size = (302, b"", None) if kind == "302" else {**GARBLED, **GARBLED_SIDE, **REFUSALS, **ECHO}[kind]
            self.send_response(code)
            if kind == "302":
                self.send_header("Location", lin.elsewhere)
            if size != "omit":
                self.send_header("Content-Length", size or str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
            self.close_connection = True

        def err(self, msg, code=200):
            self.out({"errors": [{"message": msg}]}, code)

        def do_PUT(self):
            self.rfile.read(int(self.headers["Content-Length"]))
            if lin.mode == "badput":      # resposta que não é HTTP
                self.wfile.write(b"lixo\r\n\r\n")
                self.close_connection = True
                return
            if lin.mode == "rstput":      # a conexão é cortada à força
                self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
                self.connection.shutdown(socket.SHUT_RD)
                self.rfile.close(), self.wfile.close(), self.connection.close()
                self.wfile = io.BytesIO()     # o http.server ainda dá flush nela
                self.close_connection = True
                return
            if lin.mode == "dropput":     # a conexão cai sem resposta
                self.close_connection = True
                return
            self.out({})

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
                if lin.garble in REFUSALS and not is_issue:      # recusa clara: não grava
                    return self.garbled(lin.garble)
                if lin.mode == "eatcomment" and not is_issue:     # a conexão cai antes de gravar
                    lin.mode = None
                    self.close_connection = True
                    return None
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
                if lin.garble and not is_issue:       # gravou, e a resposta chega estragada
                    return self.garbled(lin.garble)
                if lin.mode == "dropcomment-deaf" and not is_issue:   # grava, some, e a releitura também falha
                    lin.mode = "auth"
                    self.close_connection = True
                    return None
                return self.out({"data": data})
            if "issueRelationCreate(" in q:
                inp = v["in"]
                fail = lin.link_fail.pop(0) if lin.link_fail else None
                if fail == "500":
                    return self.err("Internal server error", 500)
                if fail == "429":
                    return self.err("Too many requests", 429)
                if fail == "rate":
                    return self.out({"errors": [{"message": "Rate limit exceeded", "extensions": {"code": "RATELIMITED"}}]}, 400)
                if fail == "quota":
                    return self.err(lin.quota_msg)
                if fail == "ratecode":
                    return self.out({"errors": [{"message": "Slow down, please", "extensions": {"code": "RATELIMITED"}}]}, 400)
                if fail == "ratemsg":
                    return self.err("Rate limit exceeded", 400)
                if fail == "limit":
                    return self.err("Argument Validation Error: description length limit exceeded", 400)
                if fail == "slow":
                    time.sleep(3)
                if not (lin.find(inp["issueId"]) and lin.find(inp["relatedIssueId"])):
                    return self.err("Entity not found: Issue")
                lin.relations.append({"id": f"rel-{len(lin.relations) + 1}", **inp})
                return self.out({"data": {"issueRelationCreate": {"success": True, "issueRelation": {"id": f"rel-{len(lin.relations)}", "type": inp["type"]}}}})
            if lin.mode == "strshape" and ("issueUpdate(" in q or "fileUpload(" in q):
                return self.out({"data": {"issueUpdate": "x", "fileUpload": "x"}})
            if "attachmentCreate(" in q:
                return self.garbled("502" if lin.mode == "badattach" else "attachstr")
            if "issueUpdate(" in q:
                row = lin.find(v["id"])
                if row is None or lin.mode == "noupdate" or (lin.mode == "nostate" and "stateId" in v["in"]):
                    return self.err("Entity not found: Issue" if row is None else "Internal server error")
                row.update({k: v["in"][k] for k in ("title", "description", "dueDate") if k in v["in"]})
                if lin.normalize and "description" in v["in"]:
                    row["description"] = row["description"].replace("* ", "- ")
                if "assigneeId" in v["in"]:
                    row["assignee"] = next((u for u in PEOPLE if u["id"] == v["in"]["assigneeId"]), None)
                if "stateId" in v["in"]:
                    done = v["in"]["stateId"] == "s-done"
                    row["state"] = {"id": v["in"]["stateId"], "name": "Done" if done else "Backlog",
                                    "type": "completed" if done else "backlog"}
                return self.out({"data": {"issueUpdate": {"success": True, "issue": lin.view(row)}}})
            if "fileUpload(" in q:
                here = f"http://127.0.0.1:{self.server.server_address[1]}/put"
                return self.out({"data": {"fileUpload": {"success": True, "uploadFile": {"uploadUrl": here, "assetUrl": "https://up.example/a.txt", "headers": []}}}})
            if "workflowStates(" in q:
                return self.out({"data": {"workflowStates": {"nodes": [{"id": "s", "name": "Backlog", "type": "backlog"},
                                                                       {"id": "s-qa", "name": "QA", "type": "started"},
                                                                       {"id": "s-done", "name": "Done", "type": "completed"}]}}})
            if "viewer" in q:
                return self.out({"data": {"viewer": PEOPLE[0]}})
            if "users(" in q:
                if lin.mode == "usersdown":
                    return self.err("bad gateway", 502)
                f = v["f"]
                want = (f.get("email") or (f.get("or") or [{}])[0].get("name") or {}).get("eqIgnoreCase", "").lower()
                return self.out({"data": {"users": {"nodes": [u for u in PEOPLE if want in (u["email"], u["name"])]}}})
            if "issueSubscribe(" in q:
                if lin.mode == "nosub":
                    return self.err("Internal server error")
                row, who = lin.find(v["id"]), next(u for u in PEOPLE if u["id"] == v["u"])
                if who not in row["subscribers"]["nodes"]:
                    row["subscribers"]["nodes"].append(who)
                return self.out({"data": {"issueSubscribe": {"success": True}}})
            if "issue(id" in q:
                row = lin.find(v["id"])
                if "IssueComments" in q:
                    lin.reads += 1
                    kind = lin.rereads.pop(0) if lin.rereads else None
                    if kind in GARBLED or kind == "302":
                        return self.garbled(kind)
                    if kind in ("late", "trunc"):
                        conn = {"nodes": [], "pageInfo": {"hasNextPage": kind == "trunc", "endCursor": None}}
                        return self.out({"data": {"issue": {**lin.view(row), "comments": conn}}})
                return self.out({"data": {"issue": lin.view(row)}}) if row else self.err("Entity not found: Issue")
            if "issues(" in q:
                term = v["f"]["title"]["containsIgnoreCase"].lower()
                return self.out({"data": {"issues": {"nodes": [lin.view(r) for r in lin.issues if term in r["title"].lower()]}}})
            if "teams(" in q:
                return self.out({"data": {"teams": {"nodes": [TEAM]}}})
            return self.err("consulta desconhecida da bancada")
    return Handler


class WarmPython:
    """`python3 -I -B <script>` aquecido, só para esta bancada (KG-vps-940).

    Cada chamada do tm.sh abre de 3 a 12 `python3`, e cada um gastava ~200 ms só para importar yaml e jsonschema e recompilar
    os mesmos fontes. Aqui um processo com as bibliotecas de fora do repo já importadas se bifurca a cada chamada. O script
    roda inteiro, do arquivo da árvore do caso: o compilado é guardado pela sha256 do CONTEÚDO, então o mutante nunca recebe o
    do original. Um `python3` na frente do PATH manda ao servidor só a forma `-I -B <arquivo>.py`; o resto vai ao real.
    O que muda para o script: módulo de fora já está em sys.modules, e um import que falta passaria. Por isso CADA caso roda
    antes no python3 real, como na produção; aqui rodam só os mutantes e o controle deles."""

    WARM = ("argparse", "base64", "contextlib", "datetime", "difflib", "email.utils", "fcntl", "hashlib", "importlib.util", "json",
            "mimetypes", "os", "pathlib", "random", "re", "secrets", "shlex", "shutil", "signal", "stat", "subprocess", "tempfile",
            "threading", "time", "unicodedata", "urllib.error", "urllib.parse", "urllib.request", "uuid", "yaml", "jsonschema")
    CLIENT = """import _socket, os, sys
home = os.path.dirname(sys.argv[0])
def fell(why):
    with open(os.path.join(home, "fell"), "a") as fh:
        fh.write(why + chr(10))
    os._exit(70)
mask, cwd = os.umask(0o77), os.getcwdb()
os.chdir(home)      # o caminho de um socket tem teto de ~100 letras: conecta pelo nome curto
s = _socket.socket(_socket.AF_UNIX, _socket.SOCK_STREAM)
try:
    s.connect("sock")
except OSError as e:
    fell(f"sem servidor: {e}")
part = [cwd, b"%d" % mask, b"%d" % (len(sys.argv) - 1), *map(os.fsencode, sys.argv[1:])]
part += [k + b"=" + v for k, v in os.environb.items()]
raw = b"\\0".join(part)
try:
    s.sendmsg([b"%012d" % len(raw)], [(_socket.SOL_SOCKET, _socket.SCM_RIGHTS, b"".join(n.to_bytes(4, sys.byteorder) for n in (0, 1, 2)))])
    s.sendall(raw)
    rc = s.recv(8)
except OSError as e:
    fell(f"o servidor caiu no meio: {e}")
if not rc:
    fell("sem resposta do servidor")
rc = int(rc)
if rc < 0:
    os.kill(os.getpid(), -rc)
os._exit(rc)
"""

    def __init__(self, home):
        self.home, self.real = home, shutil.which("python3")
        self.pyc = os.path.join(home, "pyc")
        os.makedirs(self.pyc)
        with open(os.path.join(home, "client.py"), "w", encoding="utf-8") as fh:
            fh.write(self.CLIENT)
        shim = os.path.join(home, "python3")
        real, client = shlex.quote(self.real), shlex.quote(os.path.join(home, "client.py"))
        with open(shim, "w", encoding="utf-8") as fh:
            fh.write(f'#!/bin/sh\ncase "$1 $2 $3" in "-I -B "*.py) shift 2; exec {real} -I -S -B {client} "$@" ;; esac\nexec {real} "$@"\n')
        os.chmod(shim, 0o700)
        self.pid, self.path = 0, os.environ["PATH"]
        if not hasattr(os, "pidfd_open"):                  # fora do Linux: tudo no python3 real, mais devagar
            return
        self.path = home + os.pathsep + self.path
        ask = "import sys; print(sys.stdout.encoding, sys.stdout.errors, sys.stderr.errors)"
        self.enc = subprocess.run([self.real, "-I", "-c", ask], capture_output=True, text=True, check=True,
                                  env={**os.environ, "LC_ALL": "C.UTF-8"}).stdout.split()
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        here = os.getcwd()
        os.chdir(home)
        srv.bind("sock")
        os.chdir(here)
        srv.listen(128)
        self.owner = os.getpid()
        self.pid = os.fork()           # antes de qualquer thread da bancada
        if self.pid == 0:
            try:
                self.serve(srv)
            finally:
                os._exit(70)
        srv.close()

    def fell(self):
        """O que o servidor deixou de atender. Uma falha dele chega ao caso como erro do script, e mataria mutante à toa."""
        with contextlib.suppress(FileNotFoundError):
            with open(os.path.join(self.home, "fell"), encoding="utf-8") as fh:
                return fh.read().split("\n")[:-1]
        return []

    def close(self):
        if self.pid:
            os.kill(self.pid, signal.SIGKILL)
            os.waitpid(self.pid, 0)

    def serve(self, srv):
        for name in self.WARM:
            with contextlib.suppress(ImportError):
                importlib.import_module(name)
        real = importlib.machinery.SourceFileLoader.source_to_code

        def cached(loader, data, path, *a, **k):
            kept = os.path.join(self.pyc, hashlib.sha256(bytes(data)).hexdigest())
            with contextlib.suppress(OSError):
                with open(kept, "rb") as fh:
                    return marshal.loads(fh.read())
            code = real(loader, data, path, *a, **k)
            part = f"{kept}.{os.getpid()}"
            with open(part, "wb") as fh:
                fh.write(marshal.dumps(code))
            os.replace(part, kept)
            return code

        importlib.machinery.SourceFileLoader.source_to_code = cached
        gc.freeze()                                        # os filhos não copiam a memória do servidor só por varrê-la
        signal.signal(signal.SIGCHLD, signal.SIG_IGN)      # o servidor não junta os filhos; cada um junta o seu
        srv.settimeout(5)
        while os.getppid() == self.owner:                  # a bancada morta leva o servidor
            try:
                conn, _ = srv.accept()
            except TimeoutError:
                continue
            if os.fork() == 0:
                srv.close()
                signal.signal(signal.SIGCHLD, signal.SIG_DFL)
                self.handle(conn, cached)
            conn.close()

    def handle(self, conn, cached):
        head, fds, _, _ = socket.recv_fds(conn, 12, 3)
        raw = b""
        while len(raw) < int(head):
            got = conn.recv(int(head) - len(raw))
            if not got:                                    # o cliente morreu no meio do pedido
                os._exit(0)
            raw += got
        cwd, mask, n, *rest = raw.split(b"\0")
        argv, env = rest[:int(n)], rest[int(n):]
        pid = os.fork()
        if pid == 0:
            conn.close()
            for at, fd in enumerate(fds):
                os.dup2(fd, at)
                os.close(fd)
            os.chdir(cwd)
            os.umask(int(mask))
            os.environb.clear()
            os.environb.update(e.split(b"=", 1) for e in env)
            time.tzset()                                   # TZ e TMPDIR são os do caso, não os do servidor
            tempfile.tempdir = None
            self.script([os.fsdecode(a) for a in argv], cached)
        for fd in fds:
            os.close(fd)
        seen, poll = os.pidfd_open(pid), select.poll()
        poll.register(seen, select.POLLIN)
        poll.register(conn, select.POLLIN | select.POLLHUP)
        if seen not in dict(poll.poll()):                  # o cliente morreu (timeout de quem chamou): o script morre junto
            os.kill(pid, signal.SIGKILL)
        code = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
        with contextlib.suppress(OSError):
            conn.sendall(b"%d" % code)
        os._exit(0)

    def script(self, argv, cached):
        enc, out, err = self.enc
        sys.stdin = open(0, encoding=enc, errors=out, closefd=False)
        sys.stdout = open(1, "w", encoding=enc, errors=out, closefd=False)
        sys.stderr = open(2, "w", encoding=enc, errors=err, closefd=False, buffering=1)
        sys.__stdin__, sys.__stdout__, sys.__stderr__ = sys.stdin, sys.stdout, sys.stderr
        sys.argv, rc = argv, 0
        main = sys.modules["__main__"] = type(sys)("__main__")
        main.__file__ = argv[0]
        try:
            with open(argv[0], "rb") as fh:
                code = cached(importlib.machinery.SourceFileLoader("__main__", argv[0]), fh.read(), argv[0])
            exec(code, main.__dict__)
        except SystemExit as e:
            rc = e.code if isinstance(e.code, int) else int(e.code is not None)
            if rc and not isinstance(e.code, int):
                print(e.code, file=sys.stderr)
        except BaseException:  # noqa: BLE001 — como o interpretador: traceback no stderr e rc 1
            sys.excepthook(*sys.exc_info())
            rc = 1
        try:
            threading._shutdown()
            atexit._run_exitfuncs()
            sys.stdout.flush()
        except BrokenPipeError:
            rc = 120
        os._exit(rc & 0xFF)


def build_tree(dst):
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "card-node.py", "quota-fallback.py", "work_now.py", "backlog-balance.py",
              "adapters/linear.py", "adapters/kg.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    os.makedirs(os.path.join(dst, ".claude", "utils", "kg"))
    shutil.copy2(os.path.join(TM_DIR, RULE), os.path.join(tm, RULE))
    shutil.copy2(os.path.join(ROOT, ".claude", "utils", "kg", "yaml_text.py"), os.path.join(dst, ".claude", "utils", "kg"))
    os.makedirs(os.path.join(dst, "ops"))
    shutil.copy2(os.path.join(ROOT, "ops", "backlog-brake-owners.txt"), os.path.join(dst, "ops"))
    os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
    os.symlink(os.path.join(KIT, "tools"), os.path.join(dst, "vendor", "kg-ssot", "tools"))
    os.symlink(os.path.join(ROOT, ".claude", "validation"), os.path.join(dst, ".claude", "validation"))
    return tm


def cited(path):
    """Os caminhos que um script monta a partir do HERE dele: `HERE / "x"`, os.path.join(HERE, "x"), "${HERE}/x" no shell."""
    here = pathlib.Path(path).resolve().parent
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if path.endswith(".sh"):
        return {here / m for m in re.findall(r"\$\{HERE\}/([\w./-]+)(?=[\"'\s])", text)}
    known, tree = {"HERE": here}, ast.parse(text)

    def at(n):
        if isinstance(n, ast.Name):
            return known.get(n.id)
        if isinstance(n, ast.Attribute):
            v = at(n.value) if n.attr == "parent" else None
            return v and v.parent
        if isinstance(n, ast.Subscript) and isinstance(n.value, ast.Attribute) and n.value.attr == "parents" and isinstance(n.slice, ast.Constant):
            v = at(n.value.value)
            return v and v.parents[n.slice.value]
        if isinstance(n, ast.BinOp) and isinstance(n.op, ast.Div) and isinstance(n.right, ast.Constant):
            v = at(n.left)
            return v and v / n.right.value
        if isinstance(n, ast.Call) and n.args and all(isinstance(a, ast.Constant) for a in n.args[1:]):
            v, name = at(n.args[0]), ast.unparse(n.func)
            if v and name in ("os.path.join", "os.path.normpath", "os.path.realpath", "os.path.abspath", "str"):
                return pathlib.Path(os.path.normpath(os.path.join(v, *(a.value for a in n.args[1:]))))
        return None

    for s in tree.body:
        if isinstance(s, ast.Assign) and isinstance(s.targets[0], ast.Name) and s.targets[0].id != "HERE" and at(s.value):
            known[s.targets[0].id] = at(s.value)
    return {v for v in map(at, ast.walk(tree)) if v}


def missing_cited(tree):
    """(citados, faltam): o que os scripts da cópia citam por HERE, e o que a árvore real tem e a cópia não."""
    tree, seen = os.path.realpath(tree), set()
    for home, _, names in os.walk(os.path.join(tree, ".claude", "utils")):
        for n in names:
            if n.endswith((".py", ".sh")):
                seen |= {os.path.relpath(p, tree) for p in cited(os.path.join(home, n))}
    return seen, sorted(p for p in seen if os.path.exists(os.path.join(ROOT, p)) and not os.path.exists(os.path.join(tree, p)))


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
        if args[:1] == ("item.create",) and "--origin" not in args:
            args = (*args, "--origin", "pedido")   # a origem é obrigatória (SAC-1295); esta bancada mede outra coisa e declara «pedido»
        env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS", "ONION_KG"))}
        env.update({"TASK_MANAGER_PROVIDER": "linear", "TM_ENV_FILE": os.path.join(self.repo, "nao-existe.env"),
                    "LINEAR_API_KEY": "lin_fake_bench", "LC_ALL": "C.UTF-8", "XDG_STATE_HOME": self.state,
                    "TM_LINEAR_ENDPOINT": f"http://127.0.0.1:{port or self.port}/graphql", **getattr(self, "extra", {})})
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
    rc, out, _ = w.run("comment.add", "SAC-1", "oi", port=REFUSED_PORT)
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


def c_lost_comment(tm=None):
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    w.lin.mode = "dropcomment"
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 0 and out.get("body") == "nota" and "entrou em SAC-1" in err, f"entrou e não foi reconhecido: rc {rc} {out} {err[:200]}")
    need(len(w.lin.comments) == 1, f"duplicou: {w.lin.comments}")
    w.lin.mode = "eatcomment"
    rc, out, err = w.run("comment.add", "SAC-1", "nota")     # o comentário antigo de texto igual não conta como entrega
    m = re.search(r"--id ([0-9a-f-]{36})", err)
    need(rc == 1 and not out and "não aparece em SAC-1" in err and m, f"não entrou: rc {rc} {out} {err[:200]}")
    rc, _, err = w.run("comment.add", "SAC-1", "nota", "--id", m[1])
    need(rc == 0 and [c["body"] for c in w.lin.comments] == ["nota", "nota"], f"a repetição pedida falhou: rc {rc} {err[:200]}")
    w.lin.mode = "dropcomment-deaf"
    rc, out, err = w.run("comment.add", "SAC-1", "dúvida")
    need(rc == 1 and not out and "NÃO CONFIRMADO" in err and w.lin.comments[-1]["id"] in err, f"dúvida mal dita: rc {rc} {out} {err[:200]}")


def c_garbled_reply(tm=None):
    """Toda resposta que não é recusa clara é perda: relê, acha pelo id e sai rc 0 com um comentário só."""
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    for kind in GARBLED:
        w.lin.garble, before = kind, len(w.lin.comments)
        rc, out, err = w.run("comment.add", "SAC-1", "nota")
        need(rc == 0 and out and out.get("id") == w.lin.comments[-1]["id"] and "entrou em SAC-1" in err, f"{kind}: rc {rc} {err[:200]}")
        need(len(w.lin.comments) == before + 1, f"{kind}: gravou {len(w.lin.comments) - before}")


def c_reread(tm=None):
    """A releitura insiste, e a que falha, vem estragada ou truncada diz «NÃO CONFIRMADO» com o --id cedo."""
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    w.lin.garble = "502"
    for first in ("late", "html"):       # a 1ª releitura não vê ou falha, a 2ª acha
        w.lin.rereads = [first]
        rc, out, err = w.run("comment.add", "SAC-1", "nota")
        need(rc == 0 and out and out.get("id") == w.lin.comments[-1]["id"], f"desistiu na 1ª releitura ({first}): rc {rc} {err[:200]}")
    for kind in ("html", "cut", "500cut", "list", "shape", "trunc"):
        w.lin.rereads = [kind] * 9
        rc, out, err = w.run("comment.add", "SAC-1", "nota")
        need(rc == 1 and not out and "NÃO CONFIRMADO" in err[:200] and f"--id {w.lin.comments[-1]['id']}" in err[:200],
             f"{kind}: rc {rc} {err[:300]}")
        need(len(err.strip().splitlines()) == 1 and "Traceback" not in err, f"{kind}: mais de uma frase: {err[:400]}")


def c_no_reread(tm=None):
    """Recusa clara e quem trouxe o --id não releem: o erro sai como veio."""
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    w.lin.reads = 0
    for kind in REFUSALS:
        if kind == "quotaise":
            continue
        w.lin.garble = kind
        rc, out, err = w.run("comment.add", "SAC-1", "nota")
        need(rc == 1 and not out and w.lin.reads == 0 and "--id" not in err, f"{kind}: rc {rc} releituras {w.lin.reads} {err[:200]}")
    w.lin.garble = "quotaise"       # a cota vale mais que o código interno: vai para o kg local, sem releitura
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 0 and out.get("pending_sync") and w.lin.reads == 0, f"cota com código interno: rc {rc} releituras {w.lin.reads} {out} {err[:200]}")
    for n, kind in enumerate(("502", "noid")):
        w.lin.garble = kind
        rc, out, err = w.run("comment.add", "SAC-1", "nota", "--id", f"00000000-0000-4000-8000-00000000000{n}")
        need(rc == 1 and not out and w.lin.reads == 0, f"com --id, {kind}: rc {rc} releituras {w.lin.reads} {err[:200]}")


def c_side_comments(tm=None):
    """due_date.set e attachment.add também comentam: id próprio, a mesma releitura, e a dúvida manda repetir só o comentário."""
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    note = os.path.join(w.repo, "a.txt")
    with open(note, "w", encoding="utf-8") as fh:
        fh.write("anexo")
    verbs = {"o prazo foi gravado": ("due_date.set", "SAC-1", "2026-12-31", "--set-by", "maestro"), "o arquivo subiu": ("attachment.add", "SAC-1", note)}
    for done, call in verbs.items():
        w.lin.garble, w.lin.rereads, before = "502", [], len(w.lin.comments)
        rc, out, err = w.run(*call)
        cid = w.lin.comments[-1]["id"] if w.lin.comments else "-"
        need(rc == 0 and cid in json.dumps(out) and len(w.lin.comments) == before + 1, f"{call[0]}: rc {rc} {out} {err[:300]}")
        w.lin.rereads = ["html"] * 9
        rc, out, err = w.run(*call)
        need(rc == 1 and not out and "NÃO CONFIRMADO" in err[:200] and f"comment.add SAC-1 --id {w.lin.comments[-1]['id']}" in err[:260]
             and done in err and "comente antes" not in err and len(err.splitlines()) == 1, f"{call[0]}, dúvida: rc {rc} {err[:400]}")


def c_side_shapes(tm=None):
    """A queda no PUT e a forma estragada fora do comentário saem numa frase, e o vínculo que falha não manda repetir o anexo."""
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    note = os.path.join(w.repo, "a.txt")
    with open(note, "w", encoding="utf-8") as fh:
        fh.write("anexo")
    add = ("attachment.add", "SAC-1", note)
    for mode, call, want in (("dropput", add, "falha de rede no PUT"), ("badput", add, "falha de rede no PUT"), ("rstput", add, "falha de rede no PUT"), ("strshape", add, "forma inesperada"),
                             ("strshape", ("due_date.set", "SAC-1", "2026-12-31", "--set-by", "maestro"), "forma inesperada")):
        w.lin.mode = mode
        rc, out, err = w.run(*call)
        need(rc == 1 and not out and want in err and len(err.splitlines()) == 1 and not w.lin.comments, f"{mode} {call[0]}: rc {rc} {err[-300:]}")
    w.lin.mode, w.lin.garble, w.lin.rereads = None, "502", ["html"] * 9
    rc, out, err = w.run(*add, "--as-attachment", "yes")
    need(rc == 1 and not out and "NÃO CONFIRMADO" in err[:200] and "o vínculo em anexos nem foi tentado" in err, f"comentário perdido com vínculo: rc {rc} {err[-300:]}")
    w.lin.garble, w.lin.rereads = None, []
    for mode in ("badattach", None):
        w.lin.mode, before = mode, len(w.lin.comments)
        rc, out, err = w.run(*add, "--as-attachment", "yes")
        need(rc == 1 and not out and len(w.lin.comments) == before + 1 and f"comment:{w.lin.comments[-1]['id']}: não repita" in err[:200]
             and len(err.splitlines()) == 1, f"vínculo {mode}: rc {rc} {err[:300]}")


def c_key_shape(tm=None):
    """A quebra de linha no fim da chave é sobra; no meio, recusa sem rede e sem mostrar a chave."""
    w = World(tm)
    w.extra = {"LINEAR_API_KEY": KEY + "\r\n"}
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 0 and out and len(w.lin.comments) == 1, f"sobra no fim: rc {rc} {err[-200:]}")
    w.extra = {"LINEAR_API_KEY": "Bearer " + KEY}      # token OAuth: o valor vai como veio, e o eco sem o prefixo também não sai
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 0 and out and len(w.lin.comments) == 2, f"Bearer: rc {rc} {err[-200:]}")
    w.lin.garble = "echo200"
    rc, out, err = w.run("comment.add", "SAC-1", "nota", "--id", "00000000-0000-4000-8000-000000000020")
    need(rc == 1 and not out and KEY[:5] not in err, f"Bearer ecoado: rc {rc} {err[-200:]}")
    w.lin.garble, before = None, len(w.lin.comments)
    for tail in ("\nx", " x", "é"):
        w.extra = {"LINEAR_API_KEY": KEY + tail}
        rc, out, err = w.run("comment.add", "SAC-1", "nota")
        need(rc == 2 and not out and "nada foi enviado" in err and KEY[:5] not in err and len(w.lin.comments) == before, f"chave {tail!r}: rc {rc} {err[-200:]}")


def c_redirect(tm=None):
    """302 não se segue, na escrita nem na leitura: o token não chega ao outro host."""
    w, other = World(tm), World(tm)
    got = []
    class Spy(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def do_GET(self):
            got.append(self.headers.get("Authorization"))
            self.send_error(500)
        do_POST = do_GET
    other.srv.RequestHandlerClass = Spy
    w.lin.elsewhere = f"http://127.0.0.1:{other.port}/x"
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    w.lin.garble = "302"
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 0 and out and not got, f"escrita: rc {rc} no outro host {got} {err[:200]}")
    w.lin.rereads = ["302"] * 9
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 1 and "NÃO CONFIRMADO" in err and not got, f"leitura: rc {rc} no outro host {got} {err[:200]}")


def c_echo(tm=None):
    """Um servidor que devolve o token no erro não o põe no stderr, nem cortado ao meio."""
    w = World(tm)
    w.extra = {"TM_LINEAR_NO_PAUSE": "1", "TM_LINEAR_TIMEOUT": "5"}
    for n, kind in enumerate(ECHO):
        w.lin.garble = kind
        rc, out, err = w.run("comment.add", "SAC-1", "nota", "--id", f"00000000-0000-4000-8000-00000000001{n}")
        need(rc == 1 and not out and KEY[:5] not in err and "Traceback" not in err, f"{kind}: rc {rc} {err[-200:]}")


def c_lean_no_list(tm=None):
    """KG-vps-858: o --lean não lista o armazém. Prova: com o registro de entrega ilegível, só a leitura completa reclama."""
    w = World(tm)
    rc, kid, err = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha")
    need(rc == 0 and kid.get("pending_sync"), f"rc {rc}: {err[:200]}")
    rc, before, _ = w.run("item.read", "SAC-1", "--lean")
    need(rc == 0 and before["identifier"] == "SAC-1" and "hierarchy" not in before, f"o --lean mudou de forma: {sorted(before)}")
    with open(os.path.join(w.root(), "delivery", f"{kid['identifier']}.json"), "w", encoding="utf-8") as fh:
        fh.write("{")
    rc, after, err = w.run("item.read", "SAC-1", "--lean")
    need(rc == 0 and after == before and "lacuna" not in err, f"o --lean leu o armazém: rc {rc} {err[:200]}")
    rc, _, err = w.run("item.read", "SAC-1")
    need(rc == 0 and "lacuna: não li as subtarefas locais" in err, f"a leitura completa calou a lacuna: rc {rc} {err[:200]}")


def c_bad_endpoint(tm=None):
    w = World(tm)
    # sem a barra final a costura não casa; o proxy morto impede que o mutante chegue ao Linear real
    w.extra = {"TM_LINEAR_ENDPOINT": f"http://127.0.0.1:{w.port}", **{k: f"http://127.0.0.1:{REFUSED_PORT}" for k in ("https_proxy", "HTTPS_PROXY")}}
    rc, out, err = w.run("comment.add", "SAC-1", "nota")
    need(rc == 2 and not out and "TM_LINEAR_ENDPOINT recusado" in err, f"costura malformada seguiu: rc {rc} {err[:200]}")
    for tail in ("", "/a b", "/a\n"):
        w.extra["TM_LINEAR_ENDPOINT"] = f"http://127.0.0.1:{w.port}{tail}"
        rc, out, err = w.run("comment.add", "SAC-1", "nota")
        need(rc == 2 and not out and "TM_LINEAR_ENDPOINT recusado" in err, f"costura {tail!r} seguiu: rc {rc} {err[:200]}")
    del w.extra["TM_LINEAR_ENDPOINT"]
    for tail in ("", "/a b", "/a\n"):
        w.extra["TM_LINEAR_UPLOADS_BASE"] = f"http://127.0.0.1:{w.port}{tail}"
        rc, out, err = w.run("item.read", "SAC-1")
        need(rc == 2 and not out and "TM_LINEAR_UPLOADS_BASE recusado" in err, f"costura dos anexos {tail!r} seguiu: rc {rc} {err[:200]}")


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
    # o armazém dos nós abre (SAC-1244): é a gravação LOCAL que tem de falhar, e não a conferência de antes da criação
    w.extra = {"TM_CARD_NODES_ROOT": w.state + "-nodes"}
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
    rc, _, _ = w.run("sync", port=REFUSED_PORT)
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
    os.mkdir(os.path.join(delivery, "KG-4.json"))
    _, _, known = w.new("quatro", "--state", "Done")
    os.rmdir(os.path.join(delivery, "KG-4.json"))
    os.mkdir(os.path.join(delivery, "KG-5.json"))
    _, _, unknown = w.new("cinco", "--state", "QA", "--team", "SAC")
    os.rmdir(os.path.join(delivery, "KG-5.json"))
    need("como foi pedido" in known and "sem o --team SAC e sem o --state QA" in unknown, f"o que se perde está errado: {known} / {unknown}")
    need(rc == 0 and out.get("title") == "três", f"card sem registro de entrega não se lê: rc {rc} {err[:200]}")
    w.lin.cap = 9
    rc, _, err = w.run("sync")
    need(rc == 0 and w.titles()[1:] == ["um", "dois", "três", "quatro", "cinco"], f"perdeu ou duplicou: rc {rc} {w.titles()} {err[:200]}")


def c_unreadable_delivery(tm=None):
    w = World(tm)
    w.new("um")
    path = os.path.join(w.root(), "delivery", "KG-1.json")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("{")
    w.lin.cap = 9
    rc, _, err = w.run("sync")
    need(rc != 0 and path in err and len(w.lin.issues) == 1, f"registro ilegível sem o caminho a consertar: rc {rc} {err[:300]}")


OLD = {"title": "T velho", "description": "D velho", "state": "Backlog"}
MINE = {"title": "T do local", "description": "D do local", "state": "Done"}
THEIRS = {"title": "T do Linear", "description": "D do Linear", "state": "In Review"}


def lost_reply(tm):
    """Card criado no Linear com a resposta perdida: no local ele segue sem confirmação."""
    w = World(tm)
    key = w.new(OLD["title"], "--description", OLD["description"])[1]["identifier"]
    w.lin.cap, w.lin.mode = 9, "dropissue"
    need(w.run("sync")[0] == 1 and len(w.lin.issues) == 2 and w.lin.mode is None, "a resposta perdida não deixou o envio incerto")
    return w, key


def edit_local(w, key, field, value):
    args = ("status.transition", key, value) if field == "state" else ("item.update", key, f"--{field}", value)
    need(w.run(*args)[0] == 0, f"a edição local de {field} falhou")


def edit_remote(w, field, value):
    w.lin.issues[-1][field] = {"id": "s-x", "name": value, "type": "started"} if field == "state" else value


def remote_values(w):
    r = w.lin.issues[-1]
    return {"title": r["title"], "description": r["description"].split("\n\nRelacionados")[0], "state": r["state"]["name"]}


def c_one_side(tm=None):
    for field in OLD:
        other = {"title": "description", "description": "state", "state": "title"}[field]
        w, key = lost_reply(tm)
        edit_local(w, key, field, MINE[field])
        edit_remote(w, other, THEIRS[other])
        rc, out, err = w.run("sync")
        want = {**OLD, field: MINE[field], other: THEIRS[other]}
        need(rc == 0 and remote_values(w) == want, f"{field} no local e {other} no Linear: rc {rc} {remote_values(w)} {err[:200]}")
        need(out["conflicts"] == [] and not err, f"conflito falso em campos diferentes: {out['conflicts']} {err[:200]}")
        need(not os.path.exists(os.path.join(w.root(), "overwritten")), "guardou cópia sem conflito")


def c_both_sides(tm=None):
    for field in OLD:
        w, key = lost_reply(tm)
        edit_local(w, key, field, MINE[field])
        edit_remote(w, field, THEIRS[field])
        rc, out, err = w.run("sync")
        need(rc == 0 and remote_values(w) == {**OLD, field: MINE[field]}, f"{field}: rc {rc} {remote_values(w)} {err[:200]}")
        need([(c["field"], c["remote"]) for c in out["conflicts"]] == [(field, "SAC-2")], f"{field} sobrescrito calado: {out}")
        path = out["conflicts"][0]["file"]
        with open(path, encoding="utf-8") as fh:
            need(fh.read() == THEIRS[field], f"a cópia de {field} não é o valor do Linear")
        need(os.stat(path).st_mode & 0o777 == 0o600, "a cópia não é 0600")
        need(all(x in err for x in (field, "SAC-2", path)), f"o aviso não diz campo, id e caminho: {err[:300]}")


def c_second_conflict(tm=None):
    w, key = lost_reply(tm)
    edit_local(w, key, "title", MINE["title"])
    edit_remote(w, "title", "Linear 1")
    folder = os.path.join(w.root(), "overwritten")
    with open(folder, "w", encoding="utf-8"):      # um arquivo no lugar da pasta: a cópia não se grava
        pass
    rc, out, _ = w.run("sync")
    need(rc == 1 and out.get("pending") == [key] and w.titles()[-1] == "Linear 1", f"sobrescreveu sem guardar: rc {rc} {out} {w.titles()}")
    os.remove(folder)
    w.lin.mode = "noupdate"
    need(w.run("sync")[0] == 1, "o envio recusado saiu com rc 0")
    need(w.run("sync")[1]["conflicts"] == [], "o mesmo valor foi guardado duas vezes")
    edit_remote(w, "title", "Linear 2")
    w.lin.mode = None
    rc, _, err = w.run("sync")
    kept = []
    for n in os.listdir(folder):
        with open(os.path.join(folder, n), encoding="utf-8") as fh:
            kept.append(fh.read())
    need(rc == 0 and w.titles()[-1] == MINE["title"] and sorted(kept) == ["Linear 1", "Linear 2"], f"rc {rc} {w.titles()} {kept} {err[:200]}")


def c_resume(tm=None):
    w, key = lost_reply(tm)
    w.lin.normalize = True
    for field, value in {**MINE, "description": "* item"}.items():
        edit_local(w, key, field, value)
    w.lin.mode = "nostate"
    rc, out, _ = w.run("sync")
    need(rc == 1 and out["conflicts"] == [] and out["pending"] == [key], f"rc {rc} {out}")
    edit_local(w, key, "description", "* item 2")      # o Linear devolveu «- item»: é o nosso envio, não edição de lá
    edit_remote(w, "title", THEIRS["title"])           # este sim é edição de lá, e o título local já tinha subido
    w.lin.mode = None
    rc, out, err = w.run("sync")
    need(rc == 0 and out["conflicts"] == [], f"tratou o próprio envio como edição do Linear: rc {rc} {out} {err[:200]}")
    need(remote_values(w) == {"title": THEIRS["title"], "description": "- item 2", "state": "Done"}, f"{remote_values(w)}")


def c_kg_killed(tm=None):
    copy = os.path.join(tempfile.mkdtemp(dir=SCRATCH), "t")
    if tm:
        shutil.copytree(os.path.abspath(os.path.join(tm, "..", "..", "..")), copy, symlinks=True)
        tm = os.path.join(copy, ".claude", "utils", "task-manager")
    else:
        tm = build_tree(copy)
    kg = os.path.join(tm, "adapters", "kg.py")
    with open(kg, encoding="utf-8") as fh:
        src = fh.read()
    mark = 'if __name__ == "__main__":'
    need(src.count(mark) == 1, "a âncora do adapter kg mudou")

    def killed(w, verb, after, *args):
        die = f'if sys.argv[1:2] == ["{verb}"]:\n    {"main(sys.argv[1:]); " if after else ""}os.kill(os.getpid(), 9)\n'
        with open(kg, "w", encoding="utf-8") as fh:
            fh.write(src.replace(mark, "import os\n" + die + mark))
        rc, out, err = w.run(*args)
        with open(kg, "w", encoding="utf-8") as fh:
            fh.write(src)
        need(rc == 1 and not out and "não sei se foi gravado" in err and "NÃO foi gravado" not in err, f"{verb}: rc {rc} {err[:300]}")
        return err
    for after in (False, True):
        w = World(tm)
        w.new("base")
        err = killed(w, "item.create", after, "item.create", "--title", "alvo", "--related", "SAC-1")
        titles = [c["title"] for c in w.run("sync", "--dry-run")[1].get("cards", [])]
        need("sync --dry-run" in err and ("alvo" in titles) == after, f"o dry-run não distingue: {titles} {err[:300]}")
        err = killed(w, "comment.add", after, "comment.add", "KG-1", "nota")
        seen = [c["body"].strip() for c in w.run("item.read", "KG-1")[1]["comments"]]
        need("item.read KG-1" in err and seen == ["nota"] * after, f"o item.read não distingue: {seen} {err[:300]}")
        w.lin.mode = "quotacomment"
        err = killed(w, "comment.add", after, "comment.add", "SAC-1", "nota remota")
        path = re.search(r"aparece em (/\S+)", err)
        need(path, f"não diz onde conferir o comentário de card remoto: {err[:300]}")
        with open(path.group(1), encoding="utf-8") as fh:
            need(("nota remota" in fh.read()) == after, "o arquivo do espelho não distingue os dois desfechos")


# ── KG-62: a origem da máquina no id local ────────────────────────────────────
def origin_file(w, text):
    base = os.path.join(w.state, "onion", "tm-local")
    os.makedirs(base, exist_ok=True)
    with open(os.path.join(base, "origin"), "w", encoding="utf-8") as fh:
        fh.write(text)


def c_origin(tm=None):
    w = World(tm)
    origin_file(w, "nb\n")
    rc, a, err = w.new("Card do notebook")
    rc2, b, _ = w.new("Outro do notebook")
    need(rc == 0 and rc2 == 0 and a.get("identifier") == "KG-nb-1" and b.get("identifier") == "KG-nb-2",
         f"o id não leva a origem do arquivo: {a.get('identifier')} {b.get('identifier')} {err[:200]}")
    w.extra = {"TM_LOCAL_ORIGIN": "vps"}
    rc, c, err = w.new("Card com a origem do ambiente")
    need(rc == 0 and c.get("identifier") == "KG-vps-3", f"TM_LOCAL_ORIGIN não vence o arquivo, ou a numeração não é do armazém: {c} {err[:200]}")
    rc, r, err = w.run("item.read", "KG-nb-1")
    need(rc == 0 and r.get("title") == "Card do notebook" and r.get("pending_sync"), f"o card com origem não se lê: rc {rc} {err[:200]}")


def c_no_origin(tm=None):
    w = World(tm)
    rc, a, err = w.new("Sem rótulo")
    need(rc == 0 and a.get("identifier") == "KG-1" and "grave o rótulo curto da máquina" in err,
         f"sem rótulo o card não nasceu KG-1 com o aviso: rc {rc} {a} {err[:300]}")
    origin_file(w, "srv.1812\n")
    rc, b, err = w.new("Rótulo inválido")
    need(rc == 0 and b.get("identifier") == "KG-2" and "rótulo de origem inválido" in err,
         f"rótulo inválido perdeu o card ou não avisou: rc {rc} {b} {err[:300]}")


def c_alias(tm=None):
    w = World(tm)
    _, old, _ = w.new("Card de antes do rótulo")
    need(old.get("identifier") == "KG-1", f"o card antigo não nasceu KG-1: {old}")
    origin_file(w, "nb\n")
    rc, r, err = w.run("item.read", "KG-nb-1")
    need(rc == 0 and r.get("title") == "Card de antes do rótulo", f"o alias KG-nb-1 não lê o KG-1 antigo: rc {rc} {err[:200]}")
    rc, _, err = w.run("status.transition", "KG-nb-1", "Done")
    need(rc == 0, f"o alias não transiciona: {err[:200]}")
    rc, r, _ = w.run("item.read", "KG-1")
    need(rc == 0 and r.get("state", {}).get("name") == "Done", f"a transição pelo alias não chegou ao KG-1: {r.get('state')}")
    rc, c, err = w.run("comment.add", "KG-nb-1", "nota pelo alias")
    need(rc == 0 and c.get("local_issue") == "KG-1", f"o comment.add pelo alias não chegou ao KG-1: rc {rc} {c} {err[:200]}")
    _, new, _ = w.new("Depois do rótulo", "--description", "ver KG-nb-1")
    need(new.get("identifier") == "KG-nb-2", f"a numeração não seguiu depois do antigo: {new}")
    w.lin.cap = 9
    rc, out, err = w.run("sync")
    need(rc == 0 and len(out.get("synced", [])) == 2, f"o sync não subiu os dois: rc {rc} {out} {err[:200]}")
    by = {r["title"]: r for r in w.lin.issues}
    desc = by["Depois do rótulo"]["description"]
    need(by["Card de antes do rótulo"]["identifier"] in desc and "KG-nb-1" not in desc,
         f"a referência pelo alias não virou o id remoto: {desc!r}")


def c_points_pending(tm=None):
    w = World(tm)
    _, a, _ = w.new("Pendente com pontos")
    rc, _, err = w.run("estimate.points", a["identifier"], "5")
    need(rc == 2 and "tm.sh sync" in err and "anote os pontos na descrição" in err, f"pontos no card pendente não foram recusados: rc {rc} {err[:200]}")
    rc, r, _ = w.run("item.read", a["identifier"])
    need(rc == 0 and r.get("estimate") is None, f"a recusa gravou os pontos no card local: {r.get('estimate')}")


def c_priority_pending(tm=None):
    w = World(tm)
    _, a, _ = w.new("Pendente com prioridade")
    rc, r, err = w.run("priority.set", a["identifier"], "urgent")
    need(rc == 0 and r.get("priority") == 1 and r.get("pending_sync") is True, f"prioridade no card pendente: rc {rc} {str(r)[:120]} {err[:200]}")
    path = os.path.join(w.root(), "delivery", a["identifier"] + ".json")
    with open(path, encoding="utf-8") as fh:
        kept = fh.read()

    def put(text):
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)

    put(json.dumps({**json.loads(kept), "status": "sending"}))
    rc, _, err = w.run("priority.set", a["identifier"], "low")
    need(rc == 2 and "envio sem confirmação" in err, f"envio sem confirmação aceitou a prioridade: rc {rc} {err[:200]}")
    put(kept)
    w.lin.cap = 9
    rc, out, err = w.run("sync")
    need(rc == 0 and w.lin.issues[-1].get("priority") == 1, f"a prioridade mudada no local não subiu: rc {rc} {w.lin.issues[-1].get('priority')} {err[:200]}")


def c_cite_remote(tm=None):
    w = World(tm)
    origin_file(w, "nb\n")
    _, a, _ = w.new("Vai subir")
    w.lin.cap = 9
    w.run("sync")
    remote = w.lin.issues[-1]["identifier"]
    rc, r, err = w.run("item.read", a["identifier"])
    need(rc == 0 and r.get("identifier") == remote and f"cite {remote}" in err,
         f"depois do sync o id local não manda citar o remoto: rc {rc} {r.get('identifier')} {err[:200]}")
    rc, c, err = w.run("comment.add", a["identifier"], "nota depois do sync")
    need(rc == 0 and c.get("issueId") == w.lin.issues[-1]["id"] and f"cite {remote}" in err,
         f"o comment.add pelo id local depois do sync não vai ao remoto ou não manda citar: rc {rc} {c} {err[:200]}")


def c_kg_pure(tm=None):
    tm = tm or TM_DIR
    root = tempfile.mkdtemp(dir=SCRATCH)
    env = {k: v for k, v in os.environ.items() if not k.startswith(("KG_", "TM_"))}
    env.update({"KG_TASKS_ROOT": os.path.join(root, "store"), "LC_ALL": "C.UTF-8"})
    p = subprocess.run(["python3", "-I", "-B", os.path.join(tm, "adapters", "kg.py"), "item.create", "--title", "Puro"],
                       capture_output=True, text=True, env=env, timeout=60)
    out = json.loads(p.stdout) if p.returncode == 0 else {}
    need(out.get("identifier") == "KG-1", f"o provider kg puro mudou de forma: rc {p.returncode} {out} {p.stderr[:200]}")


# ── KG-63: relação estruturada no card ────────────────────────────────────────
def rels(w):
    """As relações do Linear falso como (origem, tipo, destino) em identifiers."""
    return [(w.lin.find(x["issueId"])["identifier"], x["type"], w.lin.find(x["relatedIssueId"])["identifier"]) for x in w.lin.relations]


def c_link_local(tm=None):
    w = World(tm)
    _, a, _ = w.new("Bloqueia o outro")
    _, b, _ = w.new("Bloqueado pelo outro")
    rc, out, err = w.run("link.create", a["identifier"], b["identifier"], "--type", "blocks")
    need(rc == 0 and out.get("pending_sync") and out.get("created"), f"a relação local não gravou: rc {rc} {out} {err[:200]}")
    rc, ra, _ = w.run("item.read", a["identifier"])
    rc2, rb, _ = w.run("item.read", b["identifier"])
    need({"type": "blocks", "identifier": b["identifier"]} in (ra.get("relations") or []),
         f"o item.read da origem não traz a relação: {ra.get('relations')}")
    need({"type": "blocked_by", "identifier": a["identifier"]} in (rb.get("inverseRelations") or []),
         f"o item.read do destino não traz o inverso: {rb.get('inverseRelations')}")
    w.lin.cap = 9
    rc, out, err = w.run("sync")
    by = {r["title"]: r["identifier"] for r in w.lin.issues}
    want = (by["Bloqueia o outro"], "blocks", by["Bloqueado pelo outro"])
    need(rc == 0 and want in rels(w) and out.get("links_sent", 0) >= 1, f"o sync não levou a relação: rc {rc} {rels(w)} {out} {err[:200]}")
    n = len(w.lin.relations)
    rc, out, _ = w.run("sync")
    need(rc == 0 and len(w.lin.relations) == n, f"o 2º sync duplicou relação: {rels(w)}")


def c_dependencies_gap(tm=None):
    """`recorded` é null quando nada se achou e a leitura não foi completa: página a mais, issue nula, card local ilegível."""
    def deps(ident):
        rc, out, err = w.run("item.read", ident)
        need(rc == 0, f"item.read {ident}: rc {rc} {err[:200]}")
        return out["dependencies"]["recorded"], out["truncated"]["dependencies"]
    w = World(tm, cap=2)
    a, view = w.new("Remoto A")[1]["identifier"], w.lin.view
    need(deps(a) == (False, False), f"lido por inteiro e sem nada: {deps(a)}")

    def more(row):
        out = view(row)
        out["relations"] = {**out["relations"], "pageInfo": {"hasNextPage": True, "endCursor": "x"}}
        return out
    w.lin.view = more
    need(deps(a) == (None, True), f"página a mais, sem achado: {deps(a)}")
    w.lin.view = lambda row: {**view(row), "relations": None, "inverseRelations": None}
    need(deps(a) == (None, True), f"relações nulas: {deps(a)}")
    w.lin.view = view
    k = w.new("Local que espera")[1]["identifier"]
    need(deps(a) == (False, False), f"card local legível, sem relação: {deps(a)}")
    hits = [os.path.join(d, n) for d, _, names in os.walk(w.state) for n in names if n == f"{k.lower()}.kg.yaml"]
    need(len(hits) == 1, f"arquivo do card local: {hits}")
    with open(hits[0], "w", encoding="utf-8") as fh:
        fh.write("{torto")
    need(deps(a)[0] is None, f"card local ilegível: {deps(a)}")
    root = os.path.dirname(os.path.dirname(os.path.dirname(hits[0])))      # <raiz>/store/cards/<card>
    os.rename(root, root + ".fora")
    need(deps(a) == (False, False), f"sem armazém local, nada falta: {deps(a)}")
    os.symlink(root + ".sumiu", root)
    need(deps(a)[0] is None, f"armazém que é link sem destino: {deps(a)}")
    os.unlink(root)
    os.rename(root + ".fora", root)
    for shut in (root, os.path.join(root, "store")) if os.geteuid() else ():
        os.chmod(shut, 0)
        try:
            got = deps(a)[0]
        finally:
            os.chmod(shut, 0o700)
        need(got is None, f"pasta local sem permissão: {got}")
    w.run("link.create", a, "SAC-1", "--type", "blocked_by")
    w.lin.view = lambda row: more(row)
    need(deps(a) == (True, True), f"o que se achou vale, mesmo com página a mais: {deps(a)}")


def c_dependencies(tm=None):
    """SAC-1692: o item.read traz as dependências nos dois sentidos; a que espera o sync entra, a recusada não."""
    def deps(ident):
        rc, out, err = w.run("item.read", ident)
        need(rc == 0, f"item.read {ident}: rc {rc} {err[:200]}")
        return tuple(out["dependencies"][k] for k in ("depends_on", "needed_by", "recorded"))
    w = World(tm, cap=3)
    a, b = w.new("Remoto A")[1]["identifier"], w.new("Remoto B")[1]["identifier"]
    need(deps(a) == ([], [], False), f"só «related» não é dependência: {deps(a)}")
    w.run("link.create", a, b, "--type", "blocked_by")
    need((deps(a), deps(b)) == (([b], [], True), ([], [a], True)), f"os dois sentidos no Linear: {deps(a)} {deps(b)}")
    k = w.new("Local que espera")[1]["identifier"]
    need(k.startswith("KG-"), f"a cota não derrubou para o local: {k}")
    w.run("link.create", k, a, "--type", "blocked_by")
    need((deps(k), deps(a)) == (([a], [], True), ([b], [k], True)), f"a que espera o sync não entrou: {deps(k)} {deps(a)}")
    w.lin.cap = 9
    w.run("sync")
    up = w.lin.issues[-1]["identifier"]
    need(deps(a) == ([b], [up], True), f"depois do sync, só o id remoto: {deps(a)}")
    w.lin.cap = len(w.lin.issues)
    k = w.new("Local com uma recusada")[1]["identifier"]
    w.run("link.create", k, a, "--type", "blocks")
    w.run("link.create", k, b, "--type", "blocks")
    w.lin.cap, w.lin.link_fail = 9, ["pass", "limit", "500"]      # a do --related passa, a do A é recusada, a do B fica para o próximo sync
    w.run("sync")
    up2 = w.lin.issues[-1]["identifier"]
    need((deps(a), deps(b)) == (([b], [up], True), ([up2], [a], True)), f"recusada não entra, pendente entra: {deps(a)} {deps(b)}")


def c_related_structured(tm=None):
    w = World(tm)
    rc, a, err = w.new("Nasce relacionado")
    need(rc == 0 and {"type": "relates", "identifier": "SAC-1"} in (a.get("relations") or []),
         f"o --related não virou relação estruturada no card local: {a.get('relations')} {err[:200]}")
    rc, ra, _ = w.run("item.read", a["identifier"])
    need({"type": "relates", "identifier": "SAC-1"} in (ra.get("relations") or []), f"o item.read não traz a relação do --related: {ra.get('relations')}")
    w.lin.cap = 9
    w.run("sync")
    made = w.lin.issues[-1]["identifier"]
    need((made, "related", "SAC-1") in rels(w), f"o sync não levou o --related ao Linear: {rels(w)}")
    rc, b, _ = w.new("Nasce no remoto relacionado")
    need(rc == 0 and (b.get("identifier"), "related", "SAC-1") in rels(w), f"o card remoto nasceu sem a relação: {b.get('identifier')} {rels(w)}")


def c_link_remote(tm=None):
    w = World(tm, cap=9)
    _, a, _ = w.new("Remoto A")
    _, b, _ = w.new("Remoto B")
    before = len(w.lin.relations)
    for _ in range(2):
        rc, out, err = w.run("link.create", a["identifier"], b["identifier"], "--type", "duplicates")
        need(rc == 0, f"link.create remoto: rc {rc} {err[:200]}")
    need(len(w.lin.relations) == before + 1 and (a["identifier"], "duplicate", b["identifier"]) in rels(w),
         f"o link.create remoto duplicou ou não traduziu o tipo: {rels(w)}")
    rc, out, err = w.run("link.create", b["identifier"], a["identifier"], "--type", "blocked_by")
    need(rc == 0 and (a["identifier"], "blocks", b["identifier"]) in rels(w), f"blocked_by não virou blocks invertido: {rels(w)} {err[:200]}")
    rc, _, err = w.run("link.create", a["identifier"], b["identifier"], "--type", "parent")
    need(rc == 2, f"tipo sem equivalente não saiu rc 2: rc {rc}")


def c_origin_node(tm=None):
    """O card local com origem ganha as arestas no PRÓPRIO card (o card-node o reconhece como local) e sobe com o nó."""
    w = World(tm)
    origin_file(w, "nb\n")
    rc, a, err = w.new("Com origem e relacionado")
    node = a.get("node") or {}
    need(rc == 0 and a.get("identifier") == "KG-nb-1" and not node.get("error") and "tm-local" in str(node.get("graph")),
         f"o card-node não tratou KG-nb-1 como card local: {node} {err[:300]}")
    w.lin.cap = 9
    rc, out, err = w.run("sync")
    need(rc == 0 and "subiu sem nó" not in err, f"o card com origem subiu sem nó: rc {rc} {err[:300]}")


def delivery(w, key):
    """O registro de entrega do card local (links_failed, links)."""
    path = os.path.join(w.root(), "delivery", f"{key}.json")
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def c_link_refused(tm=None):
    """Relação que o provider recusa (destino inexistente) não prende o card: aviso, links_failed com o motivo, rc 1;
    o sync seguinte não a repete e sai rc 0."""
    w = World(tm)
    rc, a, err = w.run("item.create", "--title", "Relacionado a um id errado", "--related", "SAC-900")
    need(rc == 0 and a.get("pending_sync"), f"o card não nasceu local: rc {rc} {err[:200]}")
    w.lin.cap = 9
    rc, out, err = w.run("sync")
    need(rc == 1 and out.get("pending") == [] and out.get("links_refused") == 1 and "não subiu" in err
         and "tm.sh link.create" in err, f"a relação recusada prendeu o card, calou ou saiu rc 0: rc {rc} {out} {err[:300]}")
    failed = delivery(w, a["identifier"]).get("links_failed") or []
    need(len(failed) == 1 and "SAC-900" in failed[0].get("rel", "") and "not found" in failed[0].get("error", ""),
         f"o links_failed não guardou a relação com o motivo: {failed}")
    rc, out, err = w.run("sync")
    need(rc == 0 and "não subiu" not in err, f"o 2º sync repetiu a relação recusada: rc {rc} {err[:200]}")


def c_link_transient(tm=None):
    """Falha transitória (500, 429, limite de taxa) deixa a relação pendente, sem links_failed, rc 3 com a causa; o sync
    seguinte a envia."""
    for fail in ("500", "429", "rate"):
        w = World(tm)
        _, a, _ = w.new(f"Origem {fail}")
        _, b, _ = w.new(f"Destino {fail}")
        w.run("link.create", a["identifier"], b["identifier"], "--type", "blocks")
        w.lin.cap = 9
        w.lin.link_fail = [fail] * 3   # as três relações do 1º sync: o --related SAC-1 de cada card e a blocks
        rc, out, err = w.run("sync")
        e = delivery(w, a["identifier"])
        need(rc == 3 and out.get("stopped") == "transient" and "falha transitória" in err and e.get("links")
             and not e.get("links_failed") and a["identifier"] in out.get("pending", []),
             f"[{fail}] a falha transitória não ficou pendente com rc 3: rc {rc} {out} {e} {err[:300]}")
        w.lin.link_fail = []
        rc, out, err = w.run("sync")
        by = {r["title"]: r["identifier"] for r in w.lin.issues}
        need(rc == 0 and (by[f"Origem {fail}"], "blocks", by[f"Destino {fail}"]) in rels(w) and out.get("pending") == [],
             f"[{fail}] o sync seguinte não enviou a relação pendente: rc {rc} {rels(w)} {out} {err[:300]}")


def linked_world(tm, first):
    """Dois cards locais com «A blocks B», enviados num 1º sync em que as relações falham como `first` pede."""
    w = World(tm)
    _, a, _ = w.new("Origem")
    _, b, _ = w.new("Destino")
    w.run("link.create", a["identifier"], b["identifier"], "--type", "blocks")
    w.lin.cap = 9
    w.lin.link_fail = [first] * 3
    w.run("sync")
    return w, a, b


def c_link_mixed(tm=None):
    """Recusa real e falha transitória no mesmo sync: rc 1 (a falha real vence a pendência), as duas ditas."""
    w = World(tm)
    rc, a, err = w.run("item.create", "--title", "Com id errado", "--related", "SAC-900")
    _, b, _ = w.new("Destino misto")
    w.run("link.create", a["identifier"], b["identifier"], "--type", "blocks")
    w.lin.cap = 9
    w.lin.link_fail = ["pass", "500", "pass"]   # SAC-900 recusada pelo provider; a blocks em 500; o --related SAC-1 do B passa
    rc, out, err = w.run("sync")
    need(rc == 1 and out.get("links_refused") == 1 and out.get("stopped") == "transient" and "recusadas" in err
         and "falha transitória" in err, f"falha real e transitória juntas: rc {rc} {out} {err[:400]}")


def c_link_cap(tm=None):
    """A retentativa tem teto: na 2ª falha transitória seguida (TM_LINK_RETRIES=2) a relação vai para links_failed, rc 1."""
    w, a, _ = linked_world(tm, "500")
    w.extra = {"TM_LINK_RETRIES": "2"}
    w.lin.link_fail = ["500"] * 3
    rc, out, err = w.run("sync")
    failed = delivery(w, a["identifier"]).get("links_failed") or []
    need(rc == 1 and any("falhas transitórias seguidas" in f.get("error", "") for f in failed) and "foi para links_failed" in err,
         f"a retentativa não tem teto: rc {rc} {failed} {err[:300]}")
    w.lin.link_fail = []
    rc, out, err = w.run("sync")
    need(rc == 0 and "não subiu" not in err, f"a relação que bateu o teto voltou a ser tentada: rc {rc} {err[:200]}")


def c_link_retries_bad(tm=None):
    """TM_LINK_RETRIES inválido (0, «abc», vazio) para o sync com rc 2 antes de qualquer envio, nomeando a variável; o
    sync --dry-run e o sync com a fila vazia não enviam nada e por isso não o validam (rc 0)."""
    for bad in ("0", "abc", ""):
        w = World(tm)
        w.extra = {"TM_LINK_RETRIES": bad}
        rc, out, err = w.run("sync")
        need(rc == 0 and out.get("pending") == [], f"[{bad!r}] a fila vazia validou o teto: rc {rc} {out} {err[:200]}")
        _, a, _ = w.new(f"Origem {bad or 'vazio'}")
        w.lin.cap = 9
        before = len(w.lin.issues)
        rc, out, err = w.run("sync", "--dry-run")
        need(rc == 0 and out.get("pending") == [a["identifier"]] and len(w.lin.issues) == before,
             f"[{bad!r}] o dry-run validou o teto ou enviou: rc {rc} {out} {err[:200]}")
        rc, out, err = w.run("sync")
        need(rc == 2 and "TM_LINK_RETRIES inválido" in err and len(w.lin.issues) == before and "não subiu" not in err,
             f"[{bad!r}] TM_LINK_RETRIES inválido não parou antes do envio: rc {rc} {len(w.lin.issues)}/{before} {err[:300]}")
        w.extra = {}
        rc, out, err = w.run("sync")
        need(rc == 0 and out.get("pending") == [], f"[{bad!r}] com o teto válido o sync não seguiu: rc {rc} {out} {err[:200]}")


def c_link_tries_clean(tm=None):
    """A contagem de falhas transitórias (link_tries) zera quando a relação sobe e quando o provider a recusa: duas
    falhas, sobe, link_tries vazio; uma falha, recusa, link_tries vazio."""
    w, a, b = linked_world(tm, "500")
    w.lin.link_fail = ["500"] * 3
    rc, out, err = w.run("sync")
    need(rc == 3 and delivery(w, a["identifier"]).get("link_tries"), f"a 2ª falha não contou: rc {rc} {out} {err[:200]}")
    w.lin.link_fail = []
    rc, out, err = w.run("sync")
    left = {k["identifier"]: delivery(w, k["identifier"]).get("link_tries") for k in (a, b)}
    need(rc == 0 and out.get("pending") == [] and not any(left.values()),
         f"a relação subiu e o link_tries ficou sujo: rc {rc} {left} {err[:200]}")
    w = World(tm)
    _, c, _ = w.new("Transitória e depois recusada")   # o --related SAC-1 existe: a recusa vem da validação, não da releitura
    w.lin.cap = 9
    w.lin.link_fail = ["500"]
    rc, out, err = w.run("sync")
    need(rc == 3 and delivery(w, c["identifier"]).get("link_tries"), f"a falha transitória não contou: rc {rc} {out} {err[:200]}")
    w.lin.link_fail = ["limit"]
    rc, out, err = w.run("sync")
    e = delivery(w, c["identifier"])
    need(rc == 1 and e.get("links_failed") and not e.get("link_tries"),
         f"a relação recusada deixou o link_tries sujo: rc {rc} {e} {err[:200]}")


def c_quota_refused(tm=None):
    """Recusa real e cota no mesmo sync: rc 1 (a falha real vence também a cota), as duas ditas."""
    w = World(tm)
    _, a, _ = w.run("item.create", "--title", "Com id errado e cota", "--related", "SAC-900")
    _, b, _ = w.new("Destino cota mista")
    w.run("link.create", a["identifier"], b["identifier"], "--type", "blocks")
    w.lin.cap = 9
    w.lin.link_fail = ["pass", "quota", "quota"]   # SAC-900 recusada pelo provider; a blocks para por cota
    rc, out, err = w.run("sync")
    need(rc == 1 and out.get("links_refused") == 1 and out.get("stopped") == "quota" and "recusadas" in err
         and "por cota" in err, f"cota e recusa juntas: rc {rc} {out} {err[:400]}")


def c_link_network(tm=None):
    """Rede recusada (URLError) e tempo esgotado (TimeoutError) no link.create deixam a relação pendente com rc 3."""
    w, a, _ = linked_world(tm, "500")
    rc, out, err = w.run("sync", port=REFUSED_PORT)
    need(rc == 3 and out.get("stopped") == "transient" and delivery(w, a["identifier"]).get("links"),
         f"rede recusada no link.create não ficou pendente: rc {rc} {out} {err[:300]}")
    w.extra = {"TM_LINEAR_TIMEOUT": "1"}
    w.lin.link_fail = ["slow"] * 3
    rc, out, err = w.run("sync")
    need(rc == 3 and out.get("stopped") == "transient" and not delivery(w, a["identifier"]).get("links_failed"),
         f"tempo esgotado no link.create não ficou pendente: rc {rc} {out} {err[:300]}")


def c_link_rate(tm=None):
    """Limite de taxa pelo código RATELIMITED (com outra frase) ou pela frase «Rate limit exceeded» é transitório; uma
    recusa de validação que contém «limit» é recusa (rc 1)."""
    for fail, want in (("ratecode", 3), ("ratemsg", 3), ("limit", 1)):
        w, a, _ = linked_world(tm, "500")
        e = delivery(w, a["identifier"])
        w.lin.link_fail = [fail] * 3
        rc, out, err = w.run("sync")
        need(rc == want, f"[{fail}] esperado rc {want}, veio rc {rc} {out} {e} {err[:300]}")


def c_link_quota(tm=None):
    """Cota estourada no link.create para o sync (rc 3, stopped quota), sem links_failed; o sync seguinte envia."""
    w = World(tm)
    _, a, _ = w.new("Origem cota")
    _, b, _ = w.new("Destino cota")
    w.run("link.create", a["identifier"], b["identifier"], "--type", "relates")
    w.lin.cap = 9
    w.lin.link_fail = ["quota"] * 5
    rc, out, err = w.run("sync")
    e = delivery(w, a["identifier"])
    need(rc == 3 and out.get("stopped") == "quota" and "por cota" in err and e.get("links") and not e.get("links_failed"),
         f"a cota no link.create não parou o sync como cota: rc {rc} {out} {e} {err[:300]}")
    w.lin.link_fail = []
    rc, out, err = w.run("sync")
    by = {r["title"]: r["identifier"] for r in w.lin.issues}
    need(rc == 0 and (by["Origem cota"], "related", by["Destino cota"]) in rels(w), f"o sync seguinte não enviou: rc {rc} {rels(w)} {err[:200]}")


def c_link_symmetric(tm=None):
    """relates é simétrica: B relates A depois de A relates B não cria segunda, no Linear e no kg local."""
    w = World(tm, cap=9)
    _, a, _ = w.new("Simétrica A")
    _, b, _ = w.new("Simétrica B")
    w.run("link.create", a["identifier"], b["identifier"])
    n = len(w.lin.relations)
    rc, out, err = w.run("link.create", b["identifier"], a["identifier"], "--type", "relates")
    need(rc == 0 and out.get("created") is False and len(w.lin.relations) == n,
         f"B relates A duplicou no Linear: rc {rc} {out} {rels(w)} {err[:200]}")
    w = World(tm)
    _, a, _ = w.new("Local A")
    _, b, _ = w.new("Local B")
    w.run("link.create", a["identifier"], b["identifier"])
    rc, out, err = w.run("link.create", b["identifier"], a["identifier"])
    rc2, rb, _ = w.run("item.read", b["identifier"])
    need(rc == 0 and out.get("created") is False and {"type": "relates", "identifier": a["identifier"]} not in (rb.get("relations") or []),
         f"B relates A duplicou no kg local: rc {rc} {out} {rb.get('relations')} {err[:200]}")
    rc, out, err = w.run("link.create", a["identifier"], "sac-12")
    need(rc == 2 and "destino inválido" in err, f"id de fora em minúscula passou: rc {rc} {out} {err[:200]}")


def c_push_not_json(tm=None):
    """Resposta do provider que não é JSON vira falha do card, nunca traceback que derruba o sync."""
    w = World(tm)
    _, a, _ = w.new("Resposta torta")
    fake = os.path.join(w.repo, "torto.py")
    with open(fake, "w", encoding="utf-8") as fh:
        fh.write("print('isto nao e json')\n")
    probe = os.path.join(w.repo, "sonda.py")      # num python3 à parte: nesta bancada, um import que falta passaria escondido
    with open(probe, "w", encoding="utf-8") as fh:
        fh.write(PUSH_PROBE)
    p = subprocess.run(["python3", "-I", "-B", probe, os.path.join(tm or TM_DIR, "quota-fallback.py"), fake], capture_output=True, text=True, timeout=60)
    need("passou como sucesso" not in p.stdout, "resposta não-JSON passou como sucesso")
    need(p.returncode == 0 and "não é JSON" in p.stdout, f"a falha não nomeia a resposta torta: rc {p.returncode} {(p.stdout + p.stderr)[-300:]}")


PUSH_PROBE = """import os, sys
path, fake = sys.argv[1:]
sys.path.insert(0, os.path.dirname(path))
qf = sys.modules["qf"] = type(sys)("qf")
qf.__file__ = path
with open(path, encoding="utf-8") as fh:
    exec(compile(fh.read(), path, "exec"), qf.__dict__)
try:
    qf.push(qf.Remote("linear", "py", fake), "item.read", "SAC-1")
except qf.Fail as e:
    print("Fail:", e)
else:
    print("passou como sucesso")
"""


def c_link_kg_provider(tm=None):
    tm = tm or TM_DIR
    root = tempfile.mkdtemp(dir=SCRATCH)
    env = {k: v for k, v in os.environ.items() if not k.startswith(("KG_", "TM_", "LINEAR_"))}
    env.update({"KG_TASKS_ROOT": os.path.join(root, "store"), "LC_ALL": "C.UTF-8"})
    kg = ["python3", "-I", "-B", os.path.join(tm, "adapters", "kg.py")]
    for t in ("Um", "Dois"):
        subprocess.run([*kg, "item.create", "--title", t], capture_output=True, text=True, env=env, timeout=60)
    p = subprocess.run([*kg, "link.create", "KG-1", "KG-2", "--type", "relates"], capture_output=True, text=True, env=env, timeout=60)
    r = subprocess.run([*kg, "item.list"], capture_output=True, text=True, env=env, timeout=60)
    rows = {i["identifier"]: i for i in json.loads(r.stdout)["issues"]} if r.returncode == 0 else {}
    need(p.returncode == 0 and rows.get("KG-1", {}).get("relations") == [{"type": "relates", "identifier": "KG-2"}],
         f"o provider kg puro não grava ou não lista a relação: rc {p.returncode} {p.stderr[:200]} {rows.get('KG-1')}")


# ── SAC-1527: onde mora o kg_store ────────────────────────────────────────────
def people_there(row):
    return (row["assignee"] or {}).get("name"), sorted(u["name"] for u in row["subscribers"]["nodes"])


def c_people(tm=None):
    w = World(tm)
    rc, out, err = w.new("Zebra com dono", "--description", "corpo", "--assignee", "ana@example.com", "--requester", "bia@example.com")
    key = out.get("identifier")
    need(rc == 0 and out.get("pending_sync"), f"rc {rc}: {err[:200]}")
    rc, who, err = w.run("assignee.list", key)
    need(rc == 0 and who["requester"] == "bia@example.com" and who["assignee"]["name"] == "ana@example.com", f"o local perdeu as pessoas: {who} {err[:200]}")
    need(w.run("watcher.add", key, "caio@example.com")[0] == 0, "o seguidor não entrou no card local")
    w.lin.cap = 9
    rc, _, err = w.run("sync")
    row = w.lin.issues[-1]
    need(rc == 0 and people_there(row) == ("ana", ["bia", "caio"]), f"rc {rc}, subiu com {people_there(row)}: {err[:200]}")
    need(row["description"].startswith("Solicitante: bia <bia@example.com>\n\ncorpo"), f"sem a linha do solicitante: {row['description'][:80]}")


def c_people_me(tm=None):
    w = World(tm)
    rc, out, err = w.new("Zebra minha", "--assignee", "me", "--requester", "me")
    need(rc == 0 and out.get("pending_sync"), f"`me` perdeu o card na cota: rc {rc} {err[:200]}")
    w.lin.cap = 9
    need(w.run("sync")[0] == 0 and people_there(w.lin.issues[-1]) == ("dono", ["dono"]), f"`me` não virou o dono da chave: {people_there(w.lin.issues[-1])}")


def c_people_guard(tm=None):
    w = World(tm)
    rc, out, err = w.new("Zebra sem dono")
    need(rc == 0 and "sem responsável" in err, f"o aviso da guarda calou na queda: rc {rc} {err[:200]}")
    w.extra = {"TM_ASSIGNEE_GUARD": "refuse"}
    rc, _, err = w.new("Girafa sem dono")
    need(rc == 2, f"refuse não recusou: rc {rc} {err[:200]}")
    rc, _, err = w.run("item.create", "--title", "Girafa filha", "--related", "SAC-1", "--parent", out["identifier"])
    need(rc == 2, f"refuse não recusou o card de mãe local: rc {rc} {err[:200]}")
    rc, sub, err = w.run("hierarchy.subtask_create", "SAC-1", "--title", "Filha")
    need(rc == 0 and sub.get("pending_sync"), f"refuse perdeu a subtarefa na cota: rc {rc} {err[:200]}")
    w.lin.cap = 9
    rc, done, err = w.run("sync")
    need(rc == 0 and len(done["synced"]) == 2 and not done["pending"], f"refuse prendeu no armazém: rc {rc} {err[:300]}")


def c_people_lost(tm=None):
    w = World(tm)
    key = w.new("velho", "--description", "corpo", "--assignee", "ana", "--requester", "bia")[1]["identifier"]
    w.lin.cap, w.lin.mode = 9, "dropissue"
    need(w.run("sync")[0] == 1 and len(w.lin.issues) == 2, "a resposta perdida não deixou o envio incerto")
    edit_local(w, key, "description", "corpo novo")
    need(w.run("assignee.set", key, "caio")[0] == 0, "não troquei o responsável no local")
    rc, out, err = w.run("sync")
    row = w.lin.issues[-1]
    need(rc == 0 and len(w.lin.issues) == 2 and [c["field"] for c in out["conflicts"]] == ["assignee"], f"a linha do solicitante virou edição alheia: rc {rc} {out} {err[:200]}")
    need(row["description"] == "Solicitante: bia <bia@example.com>\n\ncorpo novo", f"a retomada perdeu o solicitante ou a edição: {row['description']}")
    need(people_there(row) == ("ana", ["bia"]), f"na retomada vale o responsável de lá, e o solicitante segue: {people_there(row)}")


def c_people_missing(tm=None):
    """Pessoa que o provider não acha (inexistente, ambígua, inativa) não prende o card nem a filha."""
    w = World(tm)
    want = []
    for flag, role, who, why in (("--assignee", "assignee", "ninguem@example.com", "not_found"), ("--requester", "requester", "eva", "ambiguous"),
                                 ("--requester", "requester", "saiu@example.com", "inactive")):
        mom = w.new(f"Mãe {why}")[1]["identifier"]
        rc, kid, err = w.run("item.create", "--title", f"Filha {why}", "--related", "SAC-1", "--parent", mom, flag, who)
        need(rc == 0, f"a filha não nasceu: {err[:200]}")
        need(w.run("hierarchy.subtask_create", kid["identifier"], "--title", f"Neta {why}")[0] == 0, "a neta não nasceu")
        want.append((kid["identifier"], role, who, why))
    w.lin.cap = 99
    rc, out, err = w.run("sync")
    need(rc == 0 and not out["pending"] and len(w.lin.issues) == 10, f"pessoa que falta prendeu o card: rc {rc} {out.get('failed')} {err[:300]}")
    need([(x["local"], x["role"], x["person"], x["why"]) for x in out["warnings"]] == want, f"avisos: {out['warnings']}")
    for key, role, who, _ in want:
        need(any(key in ln and who in ln and x in ln for ln in err.splitlines() for x in ("responsável", "solicitante")), f"stderr calou {key}: {err[:400]}")
        need(delivery(w, key)["people_failed"][0]["person"] == who, f"{key} não guardou o nome")
    need(w.run("sync")[1]["synced"] == [], "o 2º sync reenviou")


def c_people_net(tm=None):
    """Erro de rede ao procurar a pessoa não é «não achei»: o card espera, com a pessoa."""
    w = World(tm)
    key = w.new("Zebra com dono", "--assignee", "ana")[1]["identifier"]
    w.lin.cap, w.lin.mode = 9, "usersdown"
    rc, out, err = w.run("sync")
    need(rc == 1 and out["pending"] == [key] and len(w.lin.issues) == 1 and not out["warnings"], f"subiu sem a pessoa por falha de rede: rc {rc} {out}")
    w.lin.mode = None
    need(w.run("sync")[0] == 0 and people_there(w.lin.issues[-1])[0] == "ana", "o sync seguinte perdeu a pessoa")


def c_people_resume(tm=None):
    """Envio retomado: o responsável que está no provider vence, e a divergência sai nos conflitos com os dois valores."""
    for there, change, want in (("bia", None, ("ana", "bia@example.com")), ("ana", "--clear", (None, "ana@example.com")),
                                (None, None, ("ana", None)), ("ana", "ana@example.com", None), ("dono", "me", None)):
        w = World(tm)
        key = w.new("Zebra", "--assignee", "ana")[1]["identifier"]
        w.lin.cap, w.lin.mode = 9, "dropissue"
        need(w.run("sync")[0] == 1 and len(w.lin.issues) == 2, "a resposta perdida não deixou o envio incerto")
        if change:
            need(w.run("assignee.set", key, change)[0] == 0, "não mudei o local")
        w.lin.issues[-1]["assignee"] = next((u for u in PEOPLE if u["name"] == there), None)
        rc, out, err = w.run("sync")
        need(rc == 0 and people_there(w.lin.issues[-1])[0] == there, f"{there}/{change}: sobrescrito: rc {rc} {people_there(w.lin.issues[-1])} {err[:200]}")
        got = [(c["local_value"], c["remote_value"]) for c in out["conflicts"] if c["field"] == "assignee"]
        need(got == ([want] if want else []), f"{there}/{change}: conflitos {out['conflicts']}")
        need(("responsável" in err) == bool(want), f"{there}/{change}: stderr {err[:300]}")
        # sem responsável no local, sugerir --clear faria alguém apagar o dono certo
        need(("Para trocar" in err) == bool(want and want[0]) and "--clear" not in err, f"{there}/{change}: sugestão {err[:300]}")


def c_people_config(tm=None):
    """Configuração ilegível na queda por cota: o card vai ao armazém com aviso, não some."""
    w = World(tm)
    conf = os.path.join(w.repo, "ilegivel.conf")
    with open(conf, "w", encoding="utf-8") as fh:
        fh.write("TM_ASSIGNEE_GUARD=refuse\n")
    os.chmod(conf, 0)
    need(not os.access(conf, os.R_OK), "o caso não se monta como root")
    w.extra = {"TM_ENV_FILE": conf, "LINEAR_TEAM_ID": TEAM["id"]}
    rc, out, err = w.new("Zebra")
    need(rc == 0 and out.get("pending_sync") and "não consegui ler" in err, f"a configuração ilegível perdeu o card: rc {rc} {err[-300:]}")


def c_people_nosub(tm=None):
    w = World(tm)
    w.new("Zebra calada", "--requester", "bia")
    w.lin.cap, w.lin.mode = 9, "nosub"
    rc, out, err = w.run("sync")
    need(rc == 0 and out["synced"] and "não virou seguidor" in err and "watcher.add SAC-2 bia" in err, f"seguidor que faltou calou: rc {rc} {err[:300]}")
    need([(x["remote"], x["role"], x["person"]) for x in out["warnings"]] == [("SAC-2", "requester", "bia")], f"fora do JSON: {out['warnings']}")
    w.lin.mode, w.lin.cap = None, 1
    key = w.new("Girafa")[1]["identifier"]
    need(w.run("watcher.add", key, "caio")[0] == 0, "o seguidor não entrou no local")
    w.lin.mode, w.lin.cap = "nosub", 9
    rc, out, err = w.run("sync")
    need(rc == 0 and [(x["local"], x["role"], x["person"]) for x in out["warnings"]] == [(key, "watcher", "caio")], f"seguidor recusado fora do JSON: rc {rc} {out['warnings']}")


def store_layout(tm, vendor, own):
    """Um repo novo com a maquinaria sob teste. vendor: tem vendor/kg-ssot/tools. own: None, "product" (a raiz é a
    kg-ssot), "trap" (a raiz é a kg-ssot, e o kg_store do tools/ se denuncia ao carregar) ou "foreign" (o mesmo
    kg_store que se denuncia, num repo que não é a kg-ssot)."""
    repo = os.path.join(tempfile.mkdtemp(dir=SCRATCH), "t")
    if tm:
        shutil.copytree(os.path.abspath(os.path.join(tm, "..", "..", "..")), repo, symlinks=True)
    else:
        build_tree(repo)
    kit = KIT
    if not vendor:
        os.unlink(os.path.join(repo, "vendor", "kg-ssot", "tools"))
    if own == "product":
        os.symlink(os.path.join(kit, "tools"), os.path.join(repo, "tools"))
    elif own:
        os.makedirs(os.path.join(repo, "tools"))
        with open(os.path.join(repo, "tools", "kg_store.py"), "w", encoding="utf-8") as fh:
            fh.write("raise RuntimeError('ARMADILHA: o tools/ do repo carregou')\n")
    if own in ("product", "trap"):
        os.symlink(os.path.join(kit, "spec"), os.path.join(repo, "spec"))
    return World(os.path.join(repo, ".claude", "utils", "task-manager"))


def refused_without_store(w, says):
    for args in (("item.create", "--title", "Zebra xilofone", "--related", "SAC-1"),
                 ("hierarchy.subtask_create", "SAC-1", "--title", "Filha"), ("comment.add", "SAC-1", "nota")):
        w.lin.mode = "quotacomment" if args[0] == "comment.add" else None
        rc, out, err = w.run(*args)
        need(rc == 2 and not out and "NÃO foi gravado" in err and says in err and "Vendorize a kg-ssot" in err
             and "Traceback" not in err, f"{args[0]} sem o kg_store: rc {rc} {out} {err[-500:]}")
    need(w.root() is None, f"a recusa deixou armazém no disco: {w.root()}")


def c_store_none(tm=None):
    w = store_layout(tm, vendor=False, own=None)
    refused_without_store(w, "não há kg_store.py em")
    kg = ["python3", "-I", "-B", os.path.join(w.tm, "adapters", "kg.py")]
    env = {"PATH": os.environ.get("PATH", ""), "LC_ALL": "C.UTF-8", "KG_TASKS_ROOT": os.path.join(w.state, "kg")}
    p = subprocess.run([*kg, "--capabilities"], capture_output=True, text=True, env=env, timeout=30)
    need(p.returncode == 0 and "item.create" in p.stdout.split(), f"--capabilities sem o kg_store: rc {p.returncode} {p.stderr[:200]}")
    p = subprocess.run([*kg, "item.list"], capture_output=True, text=True, env=env, timeout=30)
    need(p.returncode == 2 and "Vendorize a kg-ssot" in p.stderr, f"kg.py sem o kg_store: rc {p.returncode} {p.stderr[-300:]}")


def c_store_foreign(tm=None):
    refused_without_store(store_layout(tm, vendor=False, own="foreign"), "não é o da kg-ssot")


def saved_local(w):
    rc, out, err = w.new("Zebra xilofone")
    need(rc == 0 and out.get("pending_sync") and "ARMADILHA" not in err, f"não gravou no local: rc {rc} {out} {err[-400:]}")
    need((out.get("node") or {}).get("id") == "KG_1", f"o card-node não achou o mesmo kg_store: {out.get('node')} {err[-300:]}")
    rc, out, err = w.run("item.read", "KG-1")
    need(rc == 0 and out.get("title") == "Zebra xilofone", f"o card gravado não se lê: rc {rc} {out} {err[-300:]}")


def c_store_own(tm=None):
    saved_local(store_layout(tm, vendor=False, own="product"))


def c_store_both(tm=None):
    saved_local(store_layout(tm, vendor=True, own="trap"))


def c_store_old_rule(tm=None):
    w = store_layout(tm, vendor=True, own=None)
    with open(os.path.join(w.tm, RULE), "w", encoding="utf-8") as fh:
        fh.write("def resolve(root='.'):\n    return None, None\n")
    saved_local(w)
    # a mesma regra antiga sem vendor: o kg.py direto diz a cura, como a queda
    os.unlink(os.path.join(w.tm, "..", "..", "..", "vendor", "kg-ssot", "tools"))
    env = {"PATH": os.environ.get("PATH", ""), "LC_ALL": "C.UTF-8", "KG_TASKS_ROOT": os.path.join(w.state, "kg")}
    p = subprocess.run(["python3", "-I", "-B", os.path.join(w.tm, "adapters", "kg.py"), "item.list"],
                       capture_output=True, text=True, env=env, timeout=30)
    need(p.returncode == 2 and "--profile full" in p.stderr, f"kg.py sem vendor e com a regra antiga: rc {p.returncode} {p.stderr[-300:]}")


CASES = [
    ("lean", "o --lean não lista o armazém local; a leitura completa segue listando (KG-vps-858)", c_lean_no_list),
    ("local", "cota recusada (HTTP 200 e 400): grava no kg, rc 0, aviso, id local, pasta 0700 fora do repo", c_local),
    ("subtask", "subtarefa de card remoto cai no local, aparece na mãe, e sobe com a mãe e o estado", c_subtask),
    ("other", "limite de requisições, autenticação, rede e uso NÃO caem para o local", c_other_errors),
    ("sync", "o sync sobe mãe, filha, relacionado e comentário, e o id local leva ao remoto", c_sync),
    ("rerun", "re-rodar o sync não duplica card nem comentário", c_rerun),
    ("crash", "queda entre criar e marcar não duplica card nem comentário", c_crash),
    ("full", "sync sem espaço para com rc 3 e nada se perde", c_sync_full),
    ("comment", "comentário recusado por cota (entrada padrão) sobe inteiro, sem criar issue", c_comment),
    ("lostcomment", "resposta perdida do comment.add: relê e diz se entrou, se não aparece ou se não confirmou (SAC-1027)", c_lost_comment),
    ("garbled", "resposta estragada depois do envio (HTML, vazia, cortada, 5xx, 408) é perda: relê e acha", c_garbled_reply),
    ("reread", "a releitura insiste; a que falha ou vem truncada diz NÃO CONFIRMADO com o --id nos 200 primeiros caracteres", c_reread),
    ("noreread", "recusa clara e --id dado não releem", c_no_reread),
    ("sidecomments", "due_date.set e attachment.add releem pelo id próprio, e a dúvida manda repetir só o comentário", c_side_comments),
    ("redirect", "302 não leva o token a outro host, na escrita nem na leitura", c_redirect),
    ("echo", "o token devolvido no erro não sai no stderr", c_echo),
    ("sideshapes", "queda no PUT e forma estragada saem numa frase; o vínculo que falha não manda repetir o anexo", c_side_shapes),
    ("keyshape", "chave com quebra de linha: no fim é sobra, no meio recusa sem mostrar", c_key_shape),
    ("badendpoint", "TM_LINEAR_ENDPOINT malformado é recusado, nunca cai no Linear real", c_bad_endpoint),
    ("gate", "o portão de busca vale no caminho local e enxerga os pendentes", c_gate),
    ("unrecorded", "sem conseguir gravar no local, o rc é o da recusa, nunca 0", c_not_recorded),
    ("parallel", "4 criações e 3 syncs ao mesmo tempo: nada se perde, nada duplica", c_parallel),
    ("editloss", "resposta perdida e edição local depois: a edição e o estado sobem antes da marca", c_edit_after_loss),
    ("editsend", "edição feita DURANTE o envio chega ao remoto", c_edit_during_send),
    ("delivery", "entrega que não se grava: a mensagem é verdadeira e repetir não duplica", c_delivery_fails),
    ("unreadable", "registro de entrega ilegível: a mensagem diz o arquivo a consertar", c_unreadable_delivery),
    ("oneside", "campo mudado num lado só: cada lado mantém a sua edição, sem conflito", c_one_side),
    ("bothsides", "mesmo campo mudado nos dois lados: vence o local, e o valor do Linear fica guardado e avisado", c_both_sides),
    ("guard", "sem guardar não sobrescreve, e o 2º conflito não apaga o 1º", c_second_conflict),
    ("resume", "item.update passa e a troca de estado falha: o próximo sync não confunde o próprio envio", c_resume),
    ("kgkilled", "adapter kg morto no meio: onde a mensagem manda conferir distingue os dois desfechos", c_kg_killed),
    ("scope", "o sync de um repo não sobe o pendente de outro", c_repo_scope),
    ("origin", "o card local nasce KG-<origem>-<n> pelo arquivo origin ou pelo TM_LOCAL_ORIGIN (KG-62)", c_origin),
    ("noorigin", "sem rótulo ou com rótulo inválido o card nasce KG-<n> com aviso, nunca se perde (KG-62)", c_no_origin),
    ("alias", "o KG-<n> antigo se lê, se move e se comenta por KG-<origem>-<n>, e o sync troca o alias pelo remoto (KG-62)", c_alias),
    ("prioritypending", "priority.set em card pendente vale na hora e sobe com ele; com envio sem confirmação, recusa (SAC-1723)", c_priority_pending),
    ("pointspending", "estimate.points em card pendente é recusado: o sync não leva pontos (SAC-1592)", c_points_pending),
    ("cite", "depois do sync o id local (leitura e comentário) manda citar o id remoto (KG-62)", c_cite_remote),
    ("kgpure", "o provider kg puro segue KG-<n> (KG-62)", c_kg_pure),
    ("dependsgap", "recorded null quando a leitura das relações não foi completa (SAC-1692)", c_dependencies_gap),
    ("depends", "dependências nos dois sentidos no item.read, com a que espera o sync (SAC-1692)", c_dependencies),
    ("linklocal", "relação entre cards locais: grava, lê dos dois lados, sobe no sync sem duplicar (KG-63)", c_link_local),
    ("related", "o --related vira relação estruturada no card local e no remoto, e o sync a leva (KG-63)", c_related_structured),
    ("linkremote", "link.create no Linear: não duplica, traduz duplicates e blocked_by, recusa tipo sem equivalente (KG-63)", c_link_remote),
    ("linkkg", "o provider kg puro grava e lista a relação (KG-63)", c_link_kg_provider),
    ("linkrefused", "relação recusada pelo provider vira aviso, links_failed com o motivo e rc 1, e não prende o card (KG-63)", c_link_refused),
    ("linktransient", "falha transitória (500, 429, limite de taxa) deixa a relação pendente, rc 3, e o sync seguinte a envia (KG-63)", c_link_transient),
    ("linkquota", "cota no link.create para o sync como cota (rc 3), sem links_failed (KG-63)", c_link_quota),
    ("linkmixed", "recusa real e falha transitória juntas: rc 1, as duas ditas (KG-63)", c_link_mixed),
    ("linkcap", "a retentativa tem teto: na N-ésima falha transitória a relação vai para links_failed (KG-63)", c_link_cap),
    ("retriesbad", "TM_LINK_RETRIES 0, «abc» ou vazio para o sync com rc 2 antes de enviar (KG-63)", c_link_retries_bad),
    ("linktries", "o link_tries zera quando a relação sobe e quando o provider a recusa (KG-63)", c_link_tries_clean),
    ("quotarefused", "recusa real e cota juntas: rc 1, as duas ditas (KG-63)", c_quota_refused),
    ("linknet", "rede recusada e tempo esgotado no link.create deixam a relação pendente, rc 3 (KG-63)", c_link_network),
    ("linkrate", "RATELIMITED e a frase de taxa são transitórios; recusa com «limit» é recusa (KG-63)", c_link_rate),
    ("linksym", "relates simétrica não duplica (Linear e kg) e id de fora em minúscula é recusado (KG-63)", c_link_symmetric),
    ("pushjson", "resposta não-JSON do provider vira falha nomeada, nunca traceback (KG-63)", c_push_not_json),
    ("originnode", "o card local com origem ganha o nó no próprio card e sobe com ele (KG-62, curado no KG-63)", c_origin_node),
    ("storenone", "repo sem vendor e sem tools: rc 2 com o que falta e a cura, nada no disco, --capabilities rc 0 (SAC-1527)", c_store_none),
    ("storeforeign", "tools/kg_store.py de outro projeto não carrega: rc 2 dizendo por quê (SAC-1527)", c_store_foreign),
    ("storeown", "só com tools/, no repo da própria kg-ssot: grava, lê e liga o nó (SAC-1527)", c_store_own),
    ("storeboth", "com vendor e tools/, vence o vendor (SAC-1527)", c_store_both),
    ("storeoldrule", "regra antiga, sem store_tools, com vendor: grava, sem traceback (SAC-1527)", c_store_old_rule),
    ("people", "responsável, solicitante e seguidor sobrevivem à queda e sobem no sync (SAC-1007)", c_people),
    ("peopleme", "`me` na queda não perde o card e vira o dono da chave no sync (SAC-1007)", c_people_me),
    ("peopleguard", "refuse vale ao nascer: não perde subtarefa na cota nem prende o sync; o aviso sai na queda (SAC-1007)", c_people_guard),
    ("peoplelost", "envio retomado: pessoas completas, linha do solicitante mantida, sem conflito falso (SAC-1007)", c_people_lost),
    ("peoplemissing", "pessoa inexistente, ambígua ou inativa não prende o card nem a filha: sobe sem ela, com aviso (SAC-1007)", c_people_missing),
    ("peoplenet", "erro de rede ao procurar a pessoa deixa o card pendente, com a pessoa (SAC-1007)", c_people_net),
    ("peopleresume", "envio retomado: o responsável do provider vence e a divergência vai aos conflitos (SAC-1007)", c_people_resume),
    ("peopleconfig", "configuração ilegível na queda por cota não perde o card (SAC-1007)", c_people_config),
    ("peoplenosub", "solicitante que não virou seguidor no sync é dito com a cura (SAC-1007)", c_people_nosub),
]
QF, LI, GA = "quota-fallback.py", "adapters/linear.py", "create-search-gate.py"
MUTANTS = [
    ("o --lean volta a listar o armazém", QF, '    if verb == "item.read" and not isinstance(data.get("hierarchy"), dict) and not', '    if False and not', "lean"),
    ("a leitura completa deixa de listar", QF, '    if verb == "item.read" and not isinstance(data.get("hierarchy"), dict) and not', '    if verb == "item.read" or not', "subtask"),
    ("dependência com os lados trocados", LI, 'refs(back, "issue"), refs(ahead, "relatedIssue")', 'refs(ahead, "relatedIssue"), refs(back, "issue")', "depends"),
    ("related vira dependência", LI, 'if n.get("type") == "blocks" and n.get(side)', "if n.get(side)", "depends"),
    ("sem gravação, diz gravada", LI, '"recorded": True if on or by else None if partial else False}', '"recorded": True}', "depends"),
    ("leitura parcial vale por inteira", LI, "None if partial else False}", "False}", "dependsgap"),
    ("relações nulas valem vazio", LI, 'not isinstance(c.get("nodes"), list) or ', "", "dependsgap"),
    ("pasta sem permissão calada", QF, "lost = bool(unread or ", "lost = bool(", "dependsgap"),
    ("card local ilegível calado", QF, "    if lost and isinstance(deps, dict)", "    if False and isinstance(deps, dict)", "dependsgap"),
    ("a que espera o sync some", QF, "isinstance(deps, dict) and pending_dependencies(cards, ident, deps)", "False", "depends"),
    ("a recusada entra", QF, ' or f"{kind}|{other}" in settled:', ":", "depends"),
    ("a pendente do lado errado", QF, '(kind == "blocked_by") == (me == ident)', '(kind == "blocked_by") != (me == ident)', "depends"),
    ("resposta perdida sem releitura", LI, "        return _comment_after_loss(iss, cid, e, verb)\n", "        raise\n", "lostcomment"),
    ("resposta perdida vira sucesso", LI, "        if hit:\n", "        if True:\n", "lostcomment"),
    ("releitura que falha vira «não aparece»", LI, "        raise TmError(f\"NÃO CONFIRMADO: ", "        raise TmError(f\"", "lostcomment"),
    ("relê uma vez só", LI, "    for wait_s in REREAD_PAUSES:\n", "    for wait_s in REREAD_PAUSES[:1]:\n", "reread"),
    ("releitura estragada escapa", LI, "        except Exception as e:\n            doubt", "        except TmError as e:\n            doubt", "reread"),
    ("releitura truncada vira certeza", LI, '"a releitura veio truncada" if trunc else None', "None", "reread"),
    ("o aviso de truncado fala por cima do veredito", LI, 'iss["id"], quiet=True)', 'iss["id"])', "reread"),
    ("o --id sai tarde", LI, "; {again}. Causa: {why}\")\n    raise", ". Causa: {why}; {again}\")\n    raise", "reread"),
    ("relê com --id dado", LI, "        if not reread or e.refused or e.rc == 2:", "        if e.refused or e.rc == 2:", "noreread"),
    ("relê com --id dado e resposta sem comentário", LI, "        if not reread:\n            raise lost\n", "", "noreread"),
    ("relê em qualquer erro", LI, "        if not reread or e.refused or e.rc == 2:", "        if not reread:", "noreread"),
    ("recusa dita pelo provedor vira perda", LI, 'r.get("success") is False:', "False:", "noreread"),
    ("5xx deixa de ser perda", LI, "clear = 400 <= e.code < 500 and e.code != 408", "clear = e.code >= 400", "garbled"),
    ("408 deixa de ser perda", LI, "clear = 400 <= e.code < 500 and e.code != 408", "clear = 400 <= e.code < 500", "garbled"),
    ("erro interno em 200 vira recusa", LI, "err.refused = _all_refused(errors) and ", "err.refused = ", "garbled"),
    ("200 sem JSON escapa", LI, "    except (ValueError, RecursionError) as e:\n        raise TmError(f\"resposta do Linear sem", "    except ZeroDivisionError as e:\n        raise TmError(f\"resposta do Linear sem", "garbled"),
    ("corpo do erro cortado escapa", LI, "        except (OSError, http.client.HTTPException) as cut:", "        except ZeroDivisionError as cut:", "garbled"),
    ("sucesso sem comentário passa", LI, "    if not (isinstance(r, dict) and r.get(\"success\") and isinstance(r.get(\"comment\"), dict) and r[\"comment\"].get(\"id\")):", "    if False:", "garbled"),
    ("tipo interno entra na lista de recusas", LI, 'REFUSED_TYPES = {', 'REFUSED_TYPES = {"internal error", ', "garbled"),
    ("graphql error entra na lista de recusas", LI, 'REFUSED_TYPES = {', 'REFUSED_TYPES = {"graphql error", ', "garbled"),
    ("tipo não nomeia recusa", LI, "str(kind).strip().lower() in REFUSED_TYPES", "False", "noreread"),
    ("RATELIMITED não nomeia recusa", LI, 'or code == "RATELIMITED" or', "or", "noreread"),
    ("basta o 1º erro ser recusa", LI, "    for e in errors:\n        if not isinstance(e, dict):\n            return False", "    for e in errors[:1]:\n        if not isinstance(e, dict):\n            return False", "garbled"),
    ("401 sem tipo vira dúvida", LI, "untyped_ok=e.code in REFUSED_STATUS", "untyped_ok=False", "noreread"),
    ("400 sem tipo vira recusa", LI, "untyped_ok=e.code in REFUSED_STATUS", "untyped_ok=clear", "garbled"),
    ("401 com tipo interno vira recusa", LI, 'not (untyped_ok and not e.get("extensions"))', "not untyped_ok", "garbled"),
    ("status manda no corpo", LI, "        if body_errors:       #", "        if False:       #", "noreread"),
    ("corpo de erros cortado vira recusa", LI, """ and '"errors"' not in raw""", "", "garbled"),
    ("corpo ilegível vira recusa", LI, "in REFUSED_STATUS and legible and", "in REFUSED_STATUS and", "garbled"),
    ("400 sem errors vira recusa", LI, "err.refused = e.code in REFUSED_STATUS and", "err.refused = clear and", "garbled"),
    ("403 e 429 sem errors viram dúvida", LI, "REFUSED_STATUS = (401, 403, 429)", "REFUSED_STATUS = (401,)", "noreread"),
    ("código interno perde para o tipo", LI, 'if code == "INTERNAL_SERVER_ERROR" and not _quota_reason([e]):', "if False:", "garbled"),
    ("JSON fundo demais escapa", LI, "    except (ValueError, RecursionError) as e:", "    except ValueError as e:", "garbled"),
    ("JSON fundo demais no erro escapa", LI, "(ValueError, AttributeError, RecursionError)", "(ValueError, AttributeError)", "garbled"),
    ("token OAuth recusado", LI, '(?i:bearer )?', "", "keyshape"),
    ("token OAuth ecoado sem o prefixo escapa", LI, "_SECRETS.update((key, key.split()[-1]))", "_SECRETS.add(key)", "keyshape"),
    ("corte à força no PUT escapa", LI, "    except (OSError, http.client.HTTPException) as e:   # queda", "    except http.client.HTTPException as e:   # queda", "sideshapes"),
    ("resposta que não é HTTP no PUT escapa", LI, "    except (OSError, http.client.HTTPException) as e:   # queda", "    except OSError as e:   # queda", "sideshapes"),
    ("cota com código interno vira dúvida", LI, " and not _quota_reason([e]):   # contradiz", ":   # contradiz", "noreread"),
    ("cala o vínculo não tentado", LI, "' · o vínculo em anexos nem foi tentado' if", "'' if", "sideshapes"),
    ("queda no PUT escapa", LI, "    except (OSError, http.client.HTTPException) as e:   # queda", "    except ZeroDivisionError as e:   # queda", "sideshapes"),
    ("forma de texto escapa", LI, "(KeyError, TypeError, ValueError, AttributeError) as e:", "(KeyError, TypeError, ValueError) as e:", "sideshapes"),
    ("vínculo que falha cala o comentário gravado", LI, 'raise TmError(f"{kept}. Causa: {\' \'.join(str(e).split())}", e.rc)', "raise", "sideshapes"),
    ("chave com sobra no fim falha", LI, '""), key)).strip()', '""), key))', "keyshape"),
    ("chave inválida chega ao http.client", LI, 'if not re.fullmatch(r"(?i:bearer )?[!-~]+", key):', "if False:", "keyshape"),
    ("errors fora de forma cortado antes da limpeza", LI, "_scrub(str(errors))[:300]", "str(errors)[:300]", "echo"),
    ("errors fora de forma escapa", LI, "    if errors is not None and not (", "    if False and not (", "garbled"),
    ("extensions em texto escapa", LI, "return x if isinstance(x, dict) else {}", "return x or {}", "garbled"),
    ("dado parcial vira recusa", LI, " and not (isinstance(data, dict) and any(data.values()))", "", "garbled"),
    ("prazo comenta sem releitura", LI, "str(uuid.uuid4()), verb=True)\n    except", "str(uuid.uuid4()), reread=False)\n    except", "sidecomments"),
    ("anexo comenta sem releitura", LI, "str(uuid.uuid4()), verb=True)\n        except", "str(uuid.uuid4()), reread=False)\n        except", "sidecomments"),
    ("dúvida do prazo manda repetir o comando", LI, 'que não duplica" if verb else', 'que não duplica" if False else', "sidecomments"),
    ("segue redirecionamento", LI, "build_opener(_NoRedirect)", "build_opener()", "redirect"),
    ("token sai na mensagem", LI, "super().__init__(_scrub(str(msg)))", "super().__init__(str(msg))", "echo"),
    ("token cortado ao meio escapa", LI, 'raw = _scrub(e.read().decode("utf-8", "replace"))', 'raw = str(e.read().decode("utf-8", "replace"))', "echo"),
    ("costura aceita espaço no caminho", LI, "(/[!-~]*)?", "(/[ -~]*)?", "badendpoint"),
    ("costura aceita sobra no fim", LI, "    m = re.fullmatch(", "    m = re.match(", "badendpoint"),
    ("releitura por qualquer comentário", LI, 'if c["id"] == cid), None)', "if True), None)", "lostcomment"),
    ("costura dos anexos malformada ignorada", LI, "elif _uploads_override:\n", "elif False:\n", "badendpoint"),
    ("costura malformada ignorada", LI, "elif _override:\n", "elif False:\n", "badendpoint"),
    ("sem queda local", QF, '    return reason_of(r) == "quota"', "    return False", "local"),
    ("qualquer erro vira cota", QF,
     '        return json.loads(r.stdout).get("reason")\n    except (ValueError, AttributeError):\n        return None',
     '        return "quota"\n    except (ValueError, AttributeError):\n        return None', "other"),
    ("limite de requisições vira cota", LI, 'r"^\\s*usage limit exceeded\\b"', 'r".*limit exceeded"', "other"),
    ("cota só com o texto exato", LI, 'r"^\\s*usage limit exceeded\\b"', 'r"^\\s*usage limit exceeded$"', "local"),
    ("edição perdida na resposta perdida", QF, '            catch_up(local, remote, key, card, e, made, conflicts)\n', "            pass\n", "editloss"),
    ("estado perdido na resposta perdida", QF, ', ("state", "status.transition"))', ")", "editloss"),
    ("envio incerto esquecido", QF, "sent=[*uncertain, birth])", "sent=[birth])", "editloss"),
    ("sobe campo que não mudou", QF, "        if all(s[field][0] == mine for s in e[\"sent\"]):", "        if False:", "oneside"),
    ("sobrescreve sem guardar", QF, "                path = keep_remote(local, key, field, ident, found[field])", "                path = \"\"", "bothsides"),
    ("conflito não visto", QF, "            if there(field, found[field]) not in [", "            if False and there(field, found[field]) not in [", "bothsides"),
    ("cópia legível por todos", QF, "os.O_EXCL, 0o600)", "os.O_EXCL, 0o644)", "bothsides"),
    ("cópia com nome fixo", QF, "{key}-{field}-{uuid.uuid4().hex[:12]}.txt", "{key}-{field}.txt", "guard"),
    ("sem cópia e sobrescreve", QF, "        raise Fail(f\"{field} de {ident} mudou", "        str(f\"{field} de {ident} mudou", "guard"),
    ("campo confirmado esquecido", QF, "            s[field][0] = mine", "            pass", "resume"),
    ("texto devolvido esquecido", QF, '                known.append(there(field, requester_line(card, back[field])[1] if field == "description" else back[field]))', "                pass", "resume"),
    ("dry-run sem o título", QF, "        out[\"cards\"] = [", "        _ = [", "kgkilled"),
    ("conferir comentário no lugar errado", QF, " if entry else\n", " if True else\n", "kgkilled"),
    ("perda de --state mal dita", QF, " not in KG_STATES - {\"backlog\"}:", " in KG_STATES:", "delivery"),
    ("edição sem trava", QF, "    with local.lock():      # a mesma trava do sync", "    if True:      # a mesma trava do sync", "editsend"),
    ("entrega só depois do card", QF, "            local.save(\"birth\", {", "            dict({", "delivery"),
    ("card gravado dito não gravado", QF, "        if card is None:\n            return not_recorded", "        if True:\n            return not_recorded", "delivery"),
    ("card sem registro fora do armazém", QF, "            card = self.kg(\"item.read\", key, \"--lean\")", "            return None", "delivery"),
    ("registro ilegível sem caminho", QF, "ilegível: conserte {path} ({e})", "ilegível ({e})", "unreadable"),
    ("cota em HTTP 400 ignorada", LI, '{raw[:500]}", reason=_error_reason(body_errors, e.code))', '{raw[:500]}")', "local"),
    ("sem trava", QF, "fcntl.flock(fh, fcntl.LOCK_EX | fcntl.LOCK_NB)", "pass", "parallel"),
    ("pasta aberta", QF, "        os.chmod(self.root, 0o700)\n", "        os.chmod(self.root, 0o755)\n", "local"),
    ("filha sem mãe no sync", QF, '("--parent", parent_remote),', '("--parent", None),', "sync"),
    ("relacionado com id local", QF, '("--description", going["description"])',
     '("--description", card.get("description"))', "sync"),
    ("enviado não marcado", QF, 'status="sent", dirty=True)\n    local.save(key, e)', 'status="sent", dirty=False)', "rerun"),
    ("envio sem o uuid", QF, '        args = ["--id", e["uuid"], "--title",', '        args = ["--title",', "crash"),
    ("envio incerto não procurado", QF, "        made = json.loads(r.stdout) if r.returncode == 0 else None",
     "        made = None", "crash"),
    ("comentário incerto não procurado", QF, '        if d["uuid"] not in there:', "        if True:", "crash"),
    ("comentário sempre reenviado", QF, '        if d["status"] == "sent":\n            continue\n', "", "comment"),
    ("cota no sync sai 0", QF, '    return 3 if out["stopped"] else 0', '    return 3 if out["stopped"] == "transient" else 0', "full"),
    ("transitória sai 0 no fim", QF, '    return 3 if out["stopped"] else 0', '    return 3 if out["stopped"] == "quota" else 0', "linktransient"),
    ("cota vence a falha real", QF, '    if out["failed"] or out["links_refused"]:\n        return 1\n',
     '    if out["stopped"] == "quota":\n        return 3\n    if out["failed"] or out["links_refused"]:\n        return 1\n', "quotarefused"),
    ("teto inválido dentro do envio", QF, "    link_retries()   # TM_LINK_RETRIES", "    pass   # TM_LINK_RETRIES", "retriesbad"),
    ("teto validado no dry-run", QF, "    if args or not queue:\n        emit(out)", "    link_retries()\n    if args or not queue:\n        emit(out)", "retriesbad"),
    ("link_tries sujo depois de subir", QF, "        done.append(sig)\n        tries.pop(sig, None)", "        done.append(sig)", "linktries"),
    ("link_tries sujo depois da recusa", QF, "            refused += 1\n            tries.pop(sig, None)", "            refused += 1", "linktries"),
    ("comentário esquecido", QF, '            e["dirty"] = True ', '            e["dirty"] = False ', "comment"),
    ("portão cego aos pendentes", GA, "        tm = search_local(provider, kind, exe, terms) + search_tm(",
     "        tm = search_tm(", "gate"),
    ("rc 0 sem registro", QF, '    return max(getattr(exc, "rc", 1), 1) if refused is None else refused.returncode', "    return 0", "unrecorded"),
    ("armazém único da máquina", QF, 'f"{slug}-{hashlib.sha256(home.encode()).hexdigest()[:8]}"', '"todos"', "scope"),
    ("mãe não mostra a filha local", QF, " or not (kids or linked):", " or True:", "subtask"),
    ("origem não passada ao kg", QF, '"KG_KEY_ORIGIN": self.origin,', '"KG_KEY_ORIGIN": "",', "origin"),
    ("rótulo inválido derruba o card", QF, "    if not ORIGIN_RE.fullmatch(tag):", "    if False:", "noorigin"),
    ("sem aviso sem rótulo", QF, "    if not local.origin:", "    if False:", "noorigin"),
    ("prioridade aceita com envio sem confirmação", QF, '            if verb == "priority.set" and entry', "            if False and entry", "prioritypending"),
    ("pontos aceitos no pendente", QF, '            if verb == "estimate.points":', "            if False:", "pointspending"),
    ("alias desligado", QF, "        return legacy if os.path.isfile(", "        return key if os.path.isfile(", "alias"),
    ("referência pelo alias não trocada", QF, "        e = local.entry(local.canon(m.group(0)))", "        e = local.entry(m.group(0))", "alias"),
    ("comentário sem alias", QF, "        ident = local.canon(ident)\n", "", "alias"),
    ("comentário sem aviso de citar o remoto", QF, '        say(f"{ident} já subiu como', '        str(f"{ident} já subiu como', "cite"),
    ("sem aviso de citar o remoto", QF, '    say(f"{key} já subiu como', '    str(f"{key} já subiu como', "cite"),
    ("relação fora do item.read", "adapters/kg.py", '"relations": [{"type": r.get("type"), "identifier": r.get("to")}', '"relations": [] and [{"type": r.get("type"), "identifier": r.get("to")}', "linklocal"),
    ("inverso esquecido", "adapters/kg.py", 'if isinstance(r, dict) and r.get("to") == key]', 'if False]', "linklocal"),
    ("relação recusada prende o card", QF, "        except Fail as exc:\n            refused += 1\n", "        except ZeroDivisionError as exc:\n            refused += 1\n", "linkrefused"),
    ("sync sem as relações", QF, '        push(remote, "link.create", e["remote"], to, "--type", kind)\n', "", "linklocal"),
    ("card-node sem a origem", "card-node.py", 'LOCAL_RE = re.compile(r"^KG-(?:[a-z]{2,8}-)?[1-9][0-9]{0,8}$")', 'LOCAL_RE = re.compile(r"^KG-[1-9][0-9]{0,8}$")', "originnode"),
    ("nó local com outro nome", "card-node.py", '        return key.upper().replace("-", "_")   # o mesmo id', '        return key.replace("-", "_")   # o mesmo id', "originnode"),
    ("--related só texto", "card-node.py", "    relate(provider, kind, exe, key, links, data)   # o --related", "    pass   # o --related", "related"),
    ("Linear duplica a relação", LI, "    if any(n.get(\"type\") == ltype", "    if False and any(n.get(\"type\") == ltype", "linkremote"),
    ("blocked_by sem inverter", LI, '(pos[1], pos[0]) if kind == "blocked_by" else ', '', "linkremote"),
    ("transitória vira recusa", QF, "        except Transient as exc:\n            tries[sig]", "        except ZeroDivisionError as exc:\n            tries[sig]", "linktransient"),
    ("transitória sai rc 0", QF, '    if not out["stopped"] and out["links_retry"]:', "    if False:", "linktransient"),
    ("5xx e 429 sem motivo", LI, "    if code is not None and (code == 429 or code >= 500):", "    if False:", "linktransient"),
    ("link.create sem motivo no JSON", LI, '(e.reason and argv[0] in REASON_VERBS)', 'False', "linkquota"),
    ("recusa de relação sai rc 0", QF, '    if out["failed"] or out["links_refused"]:\n        return 1', '    if out["failed"]:\n        return 1', "linkrefused"),
    ("recusa calada junto da transitória", QF, '        say(f"{out[\'links_refused\']} relação(ões) recusadas', '        str(f"{out[\'links_refused\']} relação(ões) recusadas', "linkmixed"),
    ("retentativa sem teto", QF, "            if tries[sig] >= cap:", "            if False:", "linkcap"),
    ("rede sem motivo", LI, 'falando com o Linear: {e.reason}", reason="transient")', 'falando com o Linear: {e.reason}")', "linknet"),
    ("tempo esgotado sem motivo", LI, '{type(e).__name__}: {e}", reason="transient")', '{type(e).__name__}: {e}")', "linknet"),
    ("RATELIMITED ignorado", LI, '_ext(e).get("code") == "RATELIMITED"', 'False', "linkrate"),
    ("frase de taxa ignorada", LI, 'RATE_RE.search(str(e.get("message", "")))', 'False', "linkrate"),
    ("RATE_RE solto", LI, r'RATE_RE = re.compile(r"^\s*rate ?limit(ed)?\b", re.I)', 'RATE_RE = re.compile(r"limit", re.I)', "linkrate"),
    ("Linear duplica a simétrica", LI, 'ltype == "related" and any(', 'False and any(', "linksym"),
    ("kg duplica a simétrica", "adapters/kg.py", 'made["created"] = not back and not any(', 'made["created"] = not any(', "linksym"),
    ("id de fora em minúscula", "adapters/kg.py", 'FOREIGN_RE = re.compile(r"^[A-Z][A-Z0-9]{0,9}-', 'FOREIGN_RE = re.compile(r"^[A-Za-z][A-Za-z0-9]{0,9}-', "linksym"),
    ("resposta não-JSON derruba o sync", QF, "    try:\n        return json.loads(r.stdout)\n    except ValueError:", "    if True:\n        return json.loads(r.stdout)\n    if False:", "pushjson"),
    ("sem o kg_store sai o rc da recusa", QF, "    if isinstance(exc, NoStore):\n        return exc.rc\n", "", "storenone"),
    ("criar não confere o kg_store", QF, "        need_store()\n        with local.lock():\n            # relê", "        with local.lock():\n            # relê", "storenone"),
    ("comentar não confere o kg_store", QF, "        need_store()\n        with local.lock():\n            key = ident", "        with local.lock():\n            key = ident", "storenone"),
    ("kg.py não diz a cura", "adapters/kg.py", "    if tools is None:\n", "    if False:\n", "storenone"),
    ("tools/ de qualquer repo", RULE, "    if not _is_source_root(root):\n", "    if False:\n", "storeforeign"),
    ("tools/ da kg-ssot ignorado", RULE, '    return own, "source"\n', '    return None, "x"\n', "storeown"),
    ("kg.py só olha o vendor", "adapters/kg.py", "    tools, why = store_tools()\n", '    tools, why = str(REPO / "vendor" / "kg-ssot" / "tools"), ""\n', "storeown"),
    ("card-node só olha o vendor", "card-node.py", 'sibling(HERE / "quota-fallback.py").store_tools()', '(None, "x")', "storeown"),
    ("tools/ vence o vendor", RULE, '    if os.path.isfile(os.path.join(vendor, "kg_store.py")):\n', "    if False:\n", "storeboth"),
    ("queda quebra com a regra antiga", QF, '        if hasattr(mod, "store_tools"):\n', "        if True:\n", "storeoldrule"),
    ("kg.py não confere o vendor com a regra antiga", "adapters/kg.py", 'if (vendor / "kg_store.py").is_file() else', "if True else", "storeoldrule"),
    ("kg.py quebra com a regra antiga", "adapters/kg.py", '        if hasattr(mod, "store_tools"):\n', "        if True:\n", "storeoldrule"),
    ("kg puro com origem fixa", "adapters/kg.py", '    o = os.environ.get("KG_KEY_ORIGIN", "").strip()', '    o = "kg"', "kgpure"),
    ("a queda esquece o responsável", QF, '("--assignee", o.get("assignee")), ', "", "people"),
    ("a queda esquece o solicitante", QF, '("--requester", o.get("requester")),\n', "\n", "people"),
    ("o sync esquece o responsável", QF, '("--assignee", (card.get("assignee") or {}).get("name")), ', "", "people"),
    ("o sync esquece o solicitante", QF, '("--requester", card.get("requester")),\n', "\n", "people"),
    ("o sync esquece o seguidor", QF, '        if (role == "watcher" or resumed) and', "        if resumed and", "people"),
    ("kg não devolve o solicitante", "adapters/kg.py", '"requester": xt.get("requester"), "watchers": list', '"watchers": list', "people"),
    ("`me` recusado na queda", QF, '               "KG_PERSON_ME": "remote"}\n', "               }\n", "peopleme"),
    ("refuse perde a subtarefa", QF, '            env["TM_ASSIGNEE_GUARD"] = "off"\n', "            pass\n", "peopleguard"),
    ("refuse prende o sync", QF, ', env={"TM_ASSIGNEE_GUARD": "off"})', ")", "peopleguard"),
    ("guarda pulada com mãe local", QF, "guard=not is_sub)", "guard=False)", "peopleguard"),
    ("aviso da guarda calado", QF, "            sys.stderr.write(r.stderr)      # o aviso", "            pass      # o aviso", "peopleguard"),
    ("linha do solicitante vira conflito", QF, '    if card.get("requester") and head', "    if False and head", "peoplelost"),
    ("reescrita apaga o solicitante", QF, 'if field == "description" and line else want', "if False else want", "peoplelost"),
    ("retomada sem as pessoas", QF, "            resumed = True\n", "", "peoplelost"),
    ("pessoa que falta prende o card", QF, "        except PersonRefused as exc:\n            if exc.role", "        except ZeroDivisionError as exc:\n            if exc.role", "peoplemissing"),
    ("nome que falta não fica no local", QF, "        e[\"people_failed\"] = lost", "        pass", "peoplemissing"),
    ("motivo da pessoa calado no JSON", LI, '        if e.reason == "person":\n            print(', "        if False:\n            print(", "peoplemissing"),
    ("rede vira pessoa que falta", LI, '        if e.reason == "person":\n            e.extra["role"] = role', '        if True:\n            e.reason, e.extra = "person", {"role": role, "person": ref, "why": "not_found"}', "peoplenet"),
    ("retomada sobrescreve o responsável", QF, "            keep_assignee(remote, key, card, made[\"identifier\"], conflicts, lost)\n", "            push(remote, \"assignee.set\", made[\"identifier\"], (card.get(\"assignee\") or {}).get(\"name\") or \"--clear\")\n", "peopleresume"),
    ("divergência do responsável calada", QF, "    if mine_id != (there or {}).get(\"id\"):", "    if False:", "peopleresume"),
    ("sugestão de apagar o dono", QF, '{mine}" if mine_id else "")', '{mine or chr(45) * 2 + "clear"}")', "peopleresume"),
    ("nome comparado sem resolver", QF, 'push(remote, "assignee.list", "--resolve", mine)["people"][0]["id"]', "mine", "peopleresume"),
    ("configuração ilegível perde o card na cota", QF, "        elif unreadable_config():", "        elif False:", "peopleconfig"),
    ("seguidor recusado fora do JSON", QF, "                lost.append(warning(role, who, exc))\n", "                pass\n", "peoplenosub"),
    ("seguidor que faltou calado", QF, '    if made.get("watcher_applied") is False:', "    if False:", "peoplenosub"),
]


# O defeito que só o python3 real vê (o importlib.util nunca foi importado): plantado, o caso dele tem de reprovar lá.
LOST_IMPORT = ("adapters/linear.py", "def v_attachment_add(args):\n",
               "def v_attachment_add(args):\n    import importlib\n    importlib.util.find_spec(\"json\")\n", "sideshapes")


class Unjudged(str):
    """Veredito de quem estourou o tempo: reprova o caso, mas não prova que ele viu o mutante."""


def verdict(fn, tm=None):
    try:
        fn(tm)
        return ""
    except AssertionError as e:
        return str(e)
    except (subprocess.TimeoutExpired, TimeoutError, concurrent.futures.TimeoutError) as e:
        return Unjudged(f"estouro de tempo {type(e).__name__}: {e}")
    except (Exception, SystemExit) as e:  # noqa: BLE001 — o caso que estoura é vermelho, nunca some; SystemExit(0) sairia verde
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


def run_mutant(i, mutant, by_key):
    """Aplica UM mutante na cópia própria dele e devolve (âncoras achadas, veredito do caso-alvo)."""
    _, fname, old, new, target = mutant
    return judge(f"mut-{i}", fname, old, new, by_key[target])


def judge(home, fname, old, new, case):
    mtm = build_tree(os.path.join(SCRATCH, home))
    path = os.path.join(mtm, fname)
    with open(path, encoding="utf-8") as fh:
        src = fh.read()
    if src.count(old) != 1:
        return src.count(old), ""
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(src.replace(old, new))
    return 1, verdict(case, mtm)


def main():
    # Em série a bancada passou do teto de 1200 s da família (KG-vps-413). Cada caso tem World próprio (porta efêmera,
    # estado e repo temporários) e cada mutante tem a sua cópia, então os blocos rodam em JOBS vagas. A CÓPIA LIMPA usa o
    # mesmo pool e o mesmo WarmPython dos mutantes: ela é o controle de que os dois, sozinhos, não reprovam caso. O map
    # preserva a ordem da saída.
    home = os.path.join(SCRATCH, "warm")
    os.makedirs(home)
    warm = WarmPython(home)
    try:
        with concurrent.futures.ThreadPoolExecutor(JOBS) as pool:
            return report(pool, warm)
    finally:
        warm.close()


def timed(fn, tm=None):
    t = time.monotonic()
    msg = verdict(fn, tm)
    return msg, time.monotonic() - t


def report(pool, warm):
    fails, ok, kills = [], 0, 0
    by_key = {k: fn for k, _, fn in CASES}
    t0 = time.monotonic()
    # CASOS: os 71, um a um, no python3 real e na cópia limpa, que tem os mesmos bytes da árvore real.
    clean = build_tree(os.path.join(SCRATCH, "clean"))
    seen, gone = missing_cited(os.path.join(SCRATCH, "clean"))
    if gone:
        fails.append(f"a cópia não tem o que o código cita por HERE; some ao build_tree: {', '.join(gone)}")
    short = build_tree(os.path.join(SCRATCH, "short"))       # a prova de que a conferência vê a falta, no python e no shell
    for n in ("work_now.py", "card-node.py", "env-check.sh"):
        os.remove(os.path.join(short, n))
    hole = missing_cited(os.path.join(SCRATCH, "short"))[1]
    if [os.path.basename(p) for p in hole] != ["card-node.py", "env-check.sh", "work_now.py"]:
        fails.append(f"a conferência dos citados não viu os três arquivos tirados da cópia: {hole}")
    lost = pool.submit(judge, "lost-import", *LOST_IMPORT[:3], by_key[LOST_IMPORT[3]])
    done = dict(zip(by_key, pool.map(lambda k: timed(by_key[k], clean), by_key)))
    found, msg = lost.result()
    if found != 1 or not msg or isinstance(msg, Unjudged) or "AttributeError" not in msg:
        fails.append(f"o import que falta, plantado, não reprovou no python3 real ({LOST_IMPORT[3]}): âncora {found}×, {msg or 'verde'}")
    tc = time.monotonic()
    os.environ["PATH"] = warm.path      # nenhum caso corre aqui: o map acima já devolveu todos
    # CONTROLE: os casos-alvo, na mesma cópia e no WarmPython dos mutantes. Os mais longos entram primeiro.
    keys = sorted({m[4] for m in MUTANTS}, key=lambda k: -done[k][1])
    spent = dict(zip(keys, pool.map(lambda k: timed(by_key[k], clean), keys)))
    for key, desc, _ in CASES:
        msg, took = done[key]
        if msg:
            fails.append(f"({key}) {desc}: {msg}")
        else:
            ok += 1
            print(f"ok   ({key}) {desc} · {took:.1f} s")
    clean_bad = [f"({k}) {m}" for k, (m, _) in spent.items() if m]
    t1 = time.monotonic()
    if clean_bad:
        fails.append("cópia limpa NÃO ficou verde: nenhum mutante conta: " + "; ".join(clean_bad))
    todo = [] if clean_bad else MUTANTS
    # Os de caso mais longo entram primeiro, para nenhum deles correr sozinho no fim; a saída segue a ordem da lista.
    order = sorted(range(len(todo)), key=lambda i: -spent[todo[i][4]][1])
    judged = dict(zip(order, pool.map(lambda i: run_mutant(i, todo[i], by_key), order)))
    results = [judged[i] for i in range(len(todo))]
    for (name, fname, _, _, target), (found, msg) in zip(todo, results):
        if found != 1:
            fails.append(f"mutante «{name}»: a âncora aparece {found}× no {fname} (a cura mudou?)")
            continue
        if isinstance(msg, Unjudged):
            fails.append(f"mutante «{name}»: não julguei, o caso ({target}) não terminou: {msg}")
        elif msg:
            kills += 1
            print(f"ok   mutante «{name}» morde ({target}): {' '.join(msg.split())[:110]}")
        else:
            fails.append(f"mutante «{name}» NÃO morde: o caso ({target}) ficou verde")
    if warm.fell():
        fails.append(f"o python3 aquecido falhou {len(warm.fell())}x ({warm.fell()[0]}): os vereditos não valem")
        kills = 0
    if fails:
        print(f"FALHA ({len(fails)}):")
        for f in fails:
            print(f"- {f}")
    print(f"tempo: casos no python3 real {tc - t0:.0f} s · controle {t1 - tc:.0f} s · mutantes {time.monotonic() - t1:.0f} s · vagas {JOBS}")
    print(f"task-manager-quota-fallback-bench: {ok}/{len(CASES)} caso(s) verdes; {kills}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'vermelha' if clean_bad else 'verde'}")
    return 1 if fails else 0


if __name__ == "__main__":
    try:
        RC = demo() if "--demo" in sys.argv[1:] else main()
    finally:
        shutil.rmtree(SCRATCH, ignore_errors=True)
    sys.exit(RC)
