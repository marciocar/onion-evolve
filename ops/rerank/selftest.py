#!/usr/bin/env python3
"""Self-test of onion-vps-rerank WITHOUT a model (stdlib only): the server with --fake-model on a socket in a temp dir,
the p95 evaluator and the wrapper's rendered units (test mode). Prints one `OK`/`FALHA` line per case and `n_fail=N`.

  python3 -I -B ops/rerank/selftest.py            # every case
  python3 -I -B ops/rerank/selftest.py --list     # the case names
Exit: 0 all passed · 1 some case failed.
"""
import datetime
import hashlib
import json
import os
import pathlib
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time

HERE = pathlib.Path(__file__).resolve().parent
# the bench plants mutants in COPIES and points here with these variables (never in the tracked files)
SERVER = pathlib.Path(os.environ.get("RERANK_ST_SERVER") or HERE / "server.py")
ALARM = pathlib.Path(os.environ.get("RERANK_ST_ALARM") or HERE / "p95-alarm.py")
WRAPPER = pathlib.Path(os.environ.get("RERANK_ST_WRAPPER") or HERE.parent / "rerank-service.sh")
KG_VECTOR = HERE.parent.parent / "vendor" / "kg-ssot" / "tools" / "kg_vector.py"
CE = "mmarco-fake@000000000000"
LOG_KEYS = {"ts", "id", "outcome", "n_cand", "queue_ms", "total_ms"}
QUESTION = "segredo-da-pergunta qual decisao sobre o reordenador"

FAILS = []
DEADLINE_ROW = [3001]  # what the server logs for a deadline; the queue case overwrites it with the measured value


def check(name, cond, detail=""):
    print(("OK    " if cond else "FALHA ") + name + ("" if cond else f"  ({detail})"))
    if not cond:
        FAILS.append(name)


class Srv:
    """The server under test: fake model files with known sha256, NOTIFY_SOCKET captured."""

    def __init__(self, tmp, ce_sha=None, tok_sha=None, extra=(), fake_delay_ms=0):
        self.tmp = tmp
        models = tmp / "models" / CE
        (models / "onnx").mkdir(parents=True, exist_ok=True)
        (models / "onnx" / "model_qint8_avx512_vnni.onnx").write_bytes(b"fake-onnx")
        (models / "tokenizer.json").write_bytes(b"{}")
        self.sock = tmp / "rerank.sock"
        self.log = tmp / "log"
        self.log.mkdir(exist_ok=True)
        self.notify = tmp / "notify.sock"
        self.n = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self.n.bind(str(self.notify))
        self.n.settimeout(15)
        env = dict(os.environ, NOTIFY_SOCKET=str(self.notify))
        env.pop("LISTEN_FDS", None)
        args = [sys.executable, "-I", "-B", str(SERVER), "--fake-model", "--socket", str(self.sock),
                "--models", str(tmp / "models"), "--ce", CE,
                "--ce-sha256", ce_sha or hashlib.sha256(b"fake-onnx").hexdigest(),
                "--ce-tokenizer-sha256", tok_sha or hashlib.sha256(b"{}").hexdigest(),
                "--embedder", "paraphrase-multilingual-minilm-l12-v2", "--kg-vector", str(KG_VECTOR),
                "--log-dir", str(self.log), "--fake-delay-ms", str(fake_delay_ms), "--read-timeout", "1", *extra]
        self.p = subprocess.Popen(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    def ready(self):
        try:
            return self.n.recv(4096).decode()
        except socket.timeout:
            return ""

    def stop(self):
        if self.p.poll() is None:
            self.p.terminate()
            try:
                self.p.wait(5)
            except subprocess.TimeoutExpired:
                self.p.kill()
        self.n.close()


def exchange(path, payload, timeout=5.0):
    """Send raw bytes, return (parsed reply or None, raw bytes)."""
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    s.connect(str(path))
    if payload:
        s.sendall(payload)
    buf = b""
    try:
        while not buf.endswith(b"\n"):
            c = s.recv(65536)
            if not c:
                break
            buf += c
    finally:
        s.close()
    try:
        return json.loads(buf), buf
    except ValueError:
        return None, buf


def req(rid="a1", **kw):
    m = {"v": 1, "op": "rerank", "id": rid, "deadline_ms": 2900, "question": QUESTION, "top": 3,
         "candidates": [{"id": f"N{i}", "graph": "docs/g.kg.yaml", "text": t} for i, t in enumerate(
             ["nada a ver", "outra coisa", "decisao sobre o reordenador qual"])]}
    m.update(kw)
    return (json.dumps(m) + "\n").encode()


def case_protocol(tmp):
    s = Srv(tmp)
    try:
        ready = s.ready()
        check("ready: READY=1 só depois de subir", ready.startswith("READY=1"), ready or s.p.stderr.read()[-400:])
        st = os.stat(s.sock)
        check("socket: modo 0660 no --socket", stat.S_ISSOCK(st.st_mode) and stat.S_IMODE(st.st_mode) == 0o660,
              oct(st.st_mode))
        m, _ = exchange(s.sock, b'{"v":1,"op":"ping","id":"p1"}\n')
        check("ping: ok, ready, server sha12, modelo, índice null",
              m and m["ok"] is True and m["ready"] is True and m["id"] == "p1" and len(m["server"]) == 12
              and m["model"] == "fake:" + CE and m["index"] is None, m)
        m, raw = exchange(s.sock, req())
        check("rerank: o mais parecido em 1º, ce finito, from client, até top",
              m and m["ok"] is True and m["id"] == "a1" and m["ranked"][0]["id"] == "N2"
              and len(m["ranked"]) <= 3 and all(r["from"] == "client" for r in m["ranked"])
              and raw.count(b"\n") == 1, raw[:300])
        check("rerank: resposta com timing e server", bool(m) and set(m["timing_ms"]) >= {"queue", "embed", "ce", "total"}
              and len(m["server"]) == 12, m)
        cases = [
            ("bad_request: não é JSON", b"isto nao e json\n", "bad_request"),
            ("bad_request: JSON que não é objeto", b"[1,2]\n", "bad_request"),
            ("version: v 2", req(v=2), "version"),
            ("bad_request: v booleano", req(v=True), "bad_request"),
            ("bad_request: top booleano", req(top=True), "bad_request"),
            ("bad_request: top acima do ce-depth", req(top=11), "bad_request"),
            ("bad_request: candidates não é lista", req(candidates="x"), "bad_request"),
            ("bad_request: candidato sem text", req(candidates=[{"id": "A", "graph": "g"}]), "bad_request"),
            ("bad_request: candidato repetido", req(candidates=[{"id": "A", "graph": "g", "text": "t"}] * 2),
             "bad_request"),
            ("bad_request: 101 candidatos", req(candidates=[{"id": f"A{i}", "graph": "g", "text": "t"}
                                                            for i in range(101)]), "bad_request"),
            ("bad_request: op desconhecido", req(op="shutdown"), "bad_request"),
            ("bad_request: deadline_ms 0", req(deadline_ms=0), "bad_request"),
            ("bad_request: id com quebra de linha (injeção)", req(rid="x\ny"), "bad_request"),
            ("too_large: linha acima de 256 KiB", b'{"v":1,"pad":"' + b"a" * (257 * 1024) + b'"}\n', "too_large"),
        ]
        for name, payload, err in cases:
            m, raw = exchange(s.sock, payload)
            check(name, m is not None and m.get("ok") is False and m.get("error") == err
                  and raw.count(b"\n") == 1, raw[:200])
        m, _ = exchange(s.sock, req(rid="x\ny"))
        check("injeção: id inválido não ecoa", m and m["id"] is None, m)
        # two lines in one connection: only the first is served, the connection closes
        m, raw = exchange(s.sock, req(rid="first") + b'{"v":1,"op":"ping","id":"second"}\n')
        check("uma troca por conexão: a 2ª linha é ignorada", m and m["id"] == "first" and raw.count(b"\n") == 1, raw[:200])
        # a client that never sends the newline gets bad_request after the read timeout, and the server lives on
        t = time.monotonic()
        so = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        so.settimeout(5)
        so.connect(str(s.sock))
        so.sendall(b'{"v":1')
        got = so.recv(4096)
        so.close()
        check("cliente lento: bad_request no read-timeout, sem pendurar",
              b'"bad_request"' in got and time.monotonic() - t < 3, got)
        # trickle: one byte every 0.4 s never renews the 1 s budget
        t = time.monotonic()
        so = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        so.settimeout(6)
        so.connect(str(s.sock))
        got = b""
        try:
            for ch in b'{"v":1,"op":"ping","id":"tr"':
                so.sendall(bytes([ch]))
                time.sleep(0.4)
        except OSError:
            pass
        try:
            got = so.recv(4096)
        except OSError:
            pass
        so.close()
        check("cliente gota a gota: o orçamento de leitura é um relógio só",
              b'"bad_request"' in got and time.monotonic() - t < 4, (got, time.monotonic() - t))
        m, _ = exchange(s.sock, b'{"v":1,"op":"ping","id":"p2"}\n')
        check("vivo depois dos ataques", m and m["ok"] is True, m)
        # the log: six keys, never the question
        logs = list(s.log.glob("requests-*.jsonl"))
        lines = [json.loads(x) for f in logs for x in f.read_text().splitlines()]
        txt = "".join(f.read_text() for f in logs)
        check("log: só as seis chaves do contrato", lines and all(set(r) == LOG_KEYS for r in lines), lines[:2])
        check("log: a pergunta e os textos nunca entram", "segredo-da-pergunta" not in txt and "reordenador" not in txt)
        check("log: modo 0640", logs and stat.S_IMODE(os.stat(logs[0]).st_mode) == 0o640)
        check("log: o ok entra com total_ms", any(r["outcome"] == "ok" and r["id"] == "a1" for r in lines), lines)
    finally:
        s.stop()


def case_queue(tmp):
    s = Srv(tmp, fake_delay_ms=700)
    try:
        s.ready()
        out = []

        def one(i):
            m, _ = exchange(s.sock, req(rid=f"q{i}"), timeout=10)
            out.append(m.get("error") if m and m.get("ok") is False else "ok")
        ts = [threading.Thread(target=one, args=(i,)) for i in range(5)]
        for t in ts:
            t.start()
            time.sleep(0.05)
        for t in ts:
            t.join()
        check("fila: 1 rodando + 2 na fila, o resto recebe busy na hora",
              out.count("busy") == 2 and out.count("ok") == 3, out)
        # deadline: with the worker busy, a request whose deadline expires in the queue never reaches the model
        res = {}

        def slow():
            res["slow"] = exchange(s.sock, req(rid="slow"), timeout=10)[0]
        t = threading.Thread(target=slow)
        t.start()
        time.sleep(0.1)
        m, _ = exchange(s.sock, req(rid="late", deadline_ms=100), timeout=10)
        t.join()
        check("deadline: vence na fila → deadline, sem rodar o modelo", m and m.get("error") == "deadline", m)
        lines = [json.loads(x) for f in s.log.glob("requests-*.jsonl") for x in f.read_text().splitlines()]
        late = [r for r in lines if r["id"] == "late"]
        check("deadline: entra no log com total_ms > 3000 (pesa no p95)",
              late and late[0]["outcome"] == "deadline" and late[0]["total_ms"] > 3000, late)
        DEADLINE_ROW[0] = late[0]["total_ms"] if late else 0
    finally:
        s.stop()


def case_fail_closed(tmp):
    s = Srv(tmp, ce_sha="0" * 64)
    try:
        try:
            rc = s.p.wait(20)
        except subprocess.TimeoutExpired:
            rc = "subiu"
        err = s.p.stderr.read() if rc != "subiu" else ""
        check("hash errado do cross-encoder: rc 2, sem READY, sem socket",
              rc == 2 and "REFUSED" in err and not s.sock.exists() and s.ready() == "", (rc, err[-300:]))
    finally:
        s.stop()
    (tmp / "notify.sock").unlink()
    s = Srv(tmp, tok_sha=hashlib.sha256(b"outro").hexdigest())
    try:
        rc = s.p.wait(20)
        check("hash errado do tokenizer: rc 2, sem READY", rc == 2 and s.ready() == "", rc)
    except subprocess.TimeoutExpired:
        check("hash errado do tokenizer: rc 2, sem READY", False, "subiu")
    finally:
        s.stop()


def case_no_socket(tmp):
    p = subprocess.run([sys.executable, "-I", "-B", str(SERVER), "--fake-model", "--models", str(tmp), "--ce", CE,
                        "--ce-sha256", "0" * 64, "--ce-tokenizer-sha256", "0" * 64,
                        "--embedder", "paraphrase-multilingual-minilm-l12-v2", "--kg-vector", str(KG_VECTOR)],
                       capture_output=True, text=True, timeout=30)
    check("sem pin válido nem socket: recusa (rc 2)", p.returncode == 2 and "REFUSED" in p.stderr, p.stderr[-200:])


def alarm(tmp, day, lines, state="active"):
    logd, ad = tmp / "alog", tmp / "alarms"
    logd.mkdir(exist_ok=True)
    fake = tmp / "systemctl"
    fake.write_text(f"#!/bin/sh\necho {state}\n")
    fake.chmod(0o755)
    f = logd / f"requests-{day}.jsonl"
    if lines is None:
        f.unlink(missing_ok=True)
    else:
        f.write_text(lines)
    p = subprocess.run([sys.executable, "-I", "-B", str(ALARM), "--log-dir", str(logd), "--alarm-dir", str(ad),
                        "--day", day, "--systemctl", str(fake)], capture_output=True, text=True, timeout=30)
    js = ad / "rerank-p95.json"
    return p.returncode, (json.loads(js.read_text()) if js.exists() else None), (ad / "rerank-p95.last-ok").exists(), ad


def alarm_nowrite(tmp, day):
    """alarm() without touching the (unreadable) log dir."""
    ad, fake = tmp / "alarms", tmp / "systemctl"
    p = subprocess.run([sys.executable, "-I", "-B", str(ALARM), "--log-dir", str(tmp / "alog"), "--alarm-dir", str(ad),
                        "--day", day, "--systemctl", str(fake)], capture_output=True, text=True, timeout=30)
    js = ad / "rerank-p95.json"
    return p.returncode, (json.loads(js.read_text()) if js.exists() else None), False, ad


def row(ms, outcome="ok"):
    return json.dumps({"ts": "2026-12-17T12:00:00.000Z", "id": "a", "outcome": outcome, "n_cand": 50,
                       "queue_ms": 0, "total_ms": ms}) + "\n"


def case_alarm(tmp):
    day = "2026-12-17"
    rc, js, ok, ad = alarm(tmp, day, "".join(row(900) for _ in range(95)) + "".join(row(4000) for _ in range(5)))
    check("alarme: p95 ≤ 3000 → .last-ok, sem .json", rc == 0 and js is None and ok, (rc, js))
    # the deadline rows carry EXACTLY what the server writes (not a friendly 3100): 10% of them must alarm
    rc, js, ok, ad = alarm(tmp, day, "".join(row(900) for _ in range(90))
                           + "".join(row(DEADLINE_ROW[0], "deadline") for _ in range(10)))
    check("alarme: p95 > 3000 (deadline conta) → stage p95, rc 1, chaves exatas",
          rc == 1 and js and js["stage"] == "p95" and js["rc"] == 1 and set(js) == {"source", "ts", "rc", "stage", "cure"}
          and js["source"] == "rerank-p95", js)
    modes = {p.name: stat.S_IMODE(p.stat().st_mode) for p in ad.iterdir()}
    check("alarme: arquivos 600, sem temporário sobrando",
          all(m == 0o600 for m in modes.values()) and not any(n.startswith(".") for n in modes), modes)
    rc, js, ok, ad = alarm(tmp, day, row(900).replace('"n_cand"', '"question":"x","n_cand"'))
    check("alarme: linha com a pergunta → stage log", rc == 1 and js and js["stage"] == "log", js)
    rc, js, ok, ad = alarm(tmp, day, None, state="inactive")
    check("alarme: serviço fora → stage down", rc == 1 and js and js["stage"] == "down", js)
    rc, js, ok, ad = alarm(tmp, day, None)
    check("alarme: dia sem tráfego → .last-ok e o .json sai", rc == 0 and js is None and ok, (rc, js))
    if os.geteuid() != 0:
        (tmp / "alog").chmod(0o000)
        try:
            rc, js, ok, ad = alarm_nowrite(tmp, day)
        finally:
            (tmp / "alog").chmod(0o755)
        check("alarme: pasta do log ilegível → stage log (nunca «sem tráfego»)", rc == 1 and js and js["stage"] == "log", js)


def case_wrapper(tmp):
    if not WRAPPER.exists():
        check("wrapper presente", False, str(WRAPPER))
        return
    env = dict(os.environ, ONION_RERANK_SERVICE_TEST="1")
    for k in ("ROOT", "UNIT_DIR", "BACKUP_DIR", "LOG_DIR", "INDEX_DIR"):
        env[f"ONION_RERANK_SERVICE_{k}"] = str(tmp / k.lower())
    env["ONION_RERANK_SERVICE_LOCK"] = str(tmp / "lock")
    p = subprocess.run(["bash", str(WRAPPER), "show"], env=env, capture_output=True, text=True, timeout=60)
    out = p.stdout
    svc = out.split("[Service]", 1)[-1]
    need = ["Type=notify", "User=onion-rerank", "Group=onion-rerank", "MemoryMax=2G", "MemorySwapMax=0",
            "CPUQuota=200%", "PrivateNetwork=yes", "RestrictAddressFamilies=AF_UNIX", "IPAddressDeny=any",
            "NoNewPrivileges=yes", "CapabilityBoundingSet=", "ProtectHome=yes", "--intra-op 2",
            "--ce-sha256 1825907d6c1a9001ff78124780bbde20a614a8c3df3b63409cf3c72c6fe5c8b4",
            "--ce-tokenizer-sha256 62c24cdc13d4c9952d63718d6c9fa4c287974249e16b7ade6d5a85e7bbb75626"]
    miss = [n for n in need if n not in svc.splitlines() and n not in svc]
    check("wrapper show: a .service tem cada limite do desenho", p.returncode == 0 and not miss, (p.returncode, miss, p.stderr[-200:]))
    check("wrapper show: nunca root nem DynamicUser", "User=root" not in out and "DynamicUser" not in out
          and "SupplementaryGroups" not in out)
    sock = out.split("[Socket]", 1)[-1].split("[Install]", 1)[0]
    check("wrapper show: o .socket é 0660 do grupo dos clientes, só Unix",
          all(x in sock.splitlines() for x in ("SocketMode=0660", "SocketUser=onion-rerank", "SocketGroup=onion-rerank-cli",
                                                "ListenStream=/run/onion-vps-rerank/rerank.sock", "Accept=no"))
          and "ListenDatagram" not in sock and not any(l.startswith("ListenStream=") and ":" in l for l in sock.splitlines()), sock)
    bad = dict(os.environ, ONION_RERANK_SERVICE_ROOT=str(tmp))
    p = subprocess.run(["bash", str(WRAPPER), "show"], env=bad, capture_output=True, text=True, timeout=60)
    check("wrapper: ONION_RERANK_SERVICE_* sem modo de teste → rc 3",
          p.returncode == 3 and "sem ONION_RERANK_SERVICE_TEST=1" in p.stderr, p.stderr[-200:])
    env2 = dict(env, ONION_RERANK_SERVICE_ROOT="/opt/onion-rerank")
    p = subprocess.run(["bash", str(WRAPPER), "show"], env=env2, capture_output=True, text=True, timeout=60)
    check("wrapper: modo de teste com caminho de produção → rc 3", p.returncode == 3, p.stderr[-200:])
    p = subprocess.run(["bash", str(WRAPPER), "verify", "--apply"], env=env, capture_output=True, text=True, timeout=60)
    check("wrapper: --apply no verify → rc 3", p.returncode == 3, p.stderr[-200:])
    p = subprocess.run(["bash", str(WRAPPER), "show", "--socket=/tmp/x"], env=env, capture_output=True, text=True, timeout=60)
    check("wrapper: opção fora da lista → rc 3", p.returncode == 3, p.stderr[-200:])
    p = subprocess.run(["bash", str(WRAPPER), "revert"], env=env, capture_output=True, text=True, timeout=60)
    check("wrapper: revert sem --apply só imprime", p.returncode == 0 and "ENSAIO" in p.stdout
          and not (tmp / "backup_dir").exists(), p.stdout[-200:])


CASES = {"protocol": case_protocol, "queue": case_queue, "fail_closed": case_fail_closed,
         "no_socket": case_no_socket, "alarm": case_alarm, "wrapper": case_wrapper}


def main(argv):
    if "--list" in argv:
        print("\n".join(CASES))
        return 0
    if not hasattr(socket, "AF_UNIX"):
        print("SKIP sem AF_UNIX")
        return 0
    only = [a for a in argv if not a.startswith("-")] or list(CASES)
    for name in only:
        with tempfile.TemporaryDirectory(prefix="rerank-st-") as d:
            try:
                CASES[name](pathlib.Path(d))
            except Exception as e:  # noqa: BLE001
                check(f"{name}: sem exceção", False, f"{type(e).__name__}: {e}")
    print(f"n_fail={len(FAILS)}")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
