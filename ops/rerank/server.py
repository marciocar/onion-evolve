#!/usr/bin/env python3
"""onion-vps-rerank: the resident reranker of kg_ask (protocol v1), served only on a local Unix socket.

Design: kg-ssot rerank-design-1217 (D_KG_ASK_RERANK_SERVICE_1217), sections 2, 4 and 5. The client is tools/kg_ask.py of
kg-ssot (#666): one line of UTF-8 JSON terminated by "\\n" in each direction, one exchange per connection.

  request  {"v":1,"op":"rerank","id":"<hex>","deadline_ms":2900,"question":"...","top":10,
            "candidates":[{"id":"D_X","graph":"...","text":"..."}]}          (at most 256 KiB, else too_large)
           {"v":1,"op":"ping","id":"<hex>"}
  response {"v":1,"id":"<same>","ok":true,"ranked":[{"id":"D_X","graph":"...","ce":-1.2,"from":"client|index"}],
            "timing_ms":{...},"index":"<sha12|null>","server":"<sha12>"}     (at most 64 KiB)
           {"v":1,"id":"...","ok":false,"error":"busy|bad_request|version|too_large|deadline|internal"}

Arm (c): the client's BM25F order is the lexical list; the vector list is the top --rrf-depth of the corpus index by
cosine with the embedded question; both fuse by RRF (k 60); the cross-encoder scores the first --ce-depth fused items
that have text, and the reply carries at most `top` of them, by ce.

Fail-closed start: the sha256 of the cross-encoder, of its tokenizer and of every embedder file (the pins come from the
MODELS of the vendored kg_vector.py, read by AST, never imported) and the index manifest are checked BEFORE anything
loads; any mismatch exits 2 without READY=1. READY=1 (sd_notify) is sent only after loading, a warm-up question and the
RSS check. The server refuses to run as root.

--fake-model is the test backend: it checks the same pinned files but never imports onnxruntime; it scores by word
overlap, so the protocol, the queue and the log are tested without a model.

The request log (requests-YYYY-MM-DD.jsonl, UTC, 0640) never carries the question nor the candidate texts.
"""
import argparse
import ast
import collections
import datetime
import hashlib
import json
import math
import os
import pathlib
import re
import socket
import sys
import threading
import time

PROTOCOL = 1
RRF_K = 60
TEXT_MAX = 1500
ID_RE = re.compile(r"\A[0-9A-Za-z_-]{1,64}\Z")
FIELD_MAX = 512          # id and graph of a candidate
QUESTION_MAX = 8192
CAND_MAX = 100
DEADLINE_MAX_MS = 10000
LOG_KEEP_DAYS = 14
# a request dropped by deadline enters the log ABOVE the alarm threshold (p95 > 3000), so it always weighs on the p95
DEADLINE_LOG_MS = 3001
CE_FILE = "onnx/model_qint8_avx512_vnni.onnx"
CE_TOKENIZER = "tokenizer.json"
CE_MAX_TOKENS = 256
INDEX_SCHEMA = "onion-rerank.index/1"
KG_VECTOR_INDEX = "kg-ssot.vector-index/1"
SELF_SHA = hashlib.sha256(pathlib.Path(__file__).read_bytes()).hexdigest()
WARMUP_Q = "qual foi a decisão sobre o reordenador?"


class Refused(Exception):
    """Start refused (rc 2): pins, index or environment do not check."""


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def check_pin(path, want, what):
    if not re.fullmatch(r"[0-9a-f]{64}", want or ""):
        raise Refused(f"{what}: pinned sha256 missing or malformed")
    if not os.path.isfile(path):
        raise Refused(f"{what}: {path} not found")
    got = sha256_file(path)
    if got != want:
        raise Refused(f"{what}: {path} sha256 {got[:12]} != pinned {want[:12]}")


def embedder_pins(kg_vector_py, name):
    """MODELS[name] of the vendored kg_vector.py, evaluated from the AST (module-level string constants resolved)."""
    tree = ast.parse(pathlib.Path(kg_vector_py).read_text(encoding="utf-8"))
    consts, models = {}, None
    for node in tree.body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            tgt = node.targets[0].id
            if isinstance(node.value, ast.Constant) and isinstance(node.value.value, str):
                consts[tgt] = node.value.value
            elif tgt == "MODELS":
                models = node.value

    class Sub(ast.NodeTransformer):
        def visit_Name(self, n):
            if n.id not in consts:
                raise Refused(f"kg_vector MODELS uses an unknown name: {n.id}")
            return ast.copy_location(ast.Constant(consts[n.id]), n)

    if models is None:
        raise Refused(f"no MODELS in {kg_vector_py}")
    spec = ast.literal_eval(Sub().visit(models)).get(name)
    if not isinstance(spec, dict) or not isinstance(spec.get("files"), dict) or spec.get("onnx") not in spec["files"]:
        raise Refused(f"embedder {name} not pinned in {kg_vector_py}")
    return spec


# ── backends ─────────────────────────────────────────────────────────────────────────────────────────────────
class FakeBackend:
    """Protocol-only model: no onnxruntime, deterministic, word overlap as score."""

    def __init__(self, delay_ms=0):
        self.delay = delay_ms / 1000.0
        self.np = None

    @staticmethod
    def _words(s):
        return set(re.findall(r"\w+", s.lower()))

    def embed_question(self, q):
        return None

    def ce(self, question, texts):
        if self.delay:
            time.sleep(self.delay)
        qw = self._words(question)
        return [float(len(qw & self._words(t))) - 0.001 * i for i, t in enumerate(texts)]


class RealBackend:
    def __init__(self, ce_dir, emb_dir, emb_spec, intra_op):
        import numpy as np
        import onnxruntime as ort
        import tokenizers
        self.np = np
        opts = ort.SessionOptions()
        opts.intra_op_num_threads = intra_op
        opts.inter_op_num_threads = 1
        opts.log_severity_level = 3
        self.ce_sess = ort.InferenceSession(str(ce_dir / CE_FILE), opts, providers=["CPUExecutionProvider"])
        self.ce_inputs = {i.name for i in self.ce_sess.get_inputs()}
        self.ce_tok = tokenizers.Tokenizer.from_file(str(ce_dir / CE_TOKENIZER))
        self.ce_tok.enable_truncation(max_length=CE_MAX_TOKENS)
        pad_id = self.ce_tok.token_to_id("<pad>")
        self.ce_tok.enable_padding(pad_id=1 if pad_id is None else pad_id, pad_token="<pad>")
        self.emb_sess = ort.InferenceSession(str(emb_dir / emb_spec["onnx"]), opts, providers=["CPUExecutionProvider"])
        self.emb_inputs = {i.name for i in self.emb_sess.get_inputs()}
        self.emb_tok = tokenizers.Tokenizer.from_file(str(emb_dir / "tokenizer.json"))
        self.emb_tok.enable_truncation(max_length=emb_spec["max_tokens"], direction="right")
        self.emb_tok.no_padding()
        self.dim = emb_spec["dim"]

    def embed_question(self, text):
        """The same computation as kg_vector.Embedder.embed: mean of the token vectors, L2-normalised."""
        np = self.np
        e = self.emb_tok.encode(text)
        ids = np.array([e.ids], dtype=np.int64)
        feed = {"input_ids": ids}
        if "attention_mask" in self.emb_inputs:
            feed["attention_mask"] = np.array([e.attention_mask], dtype=np.int64)
        if "token_type_ids" in self.emb_inputs:
            feed["token_type_ids"] = np.zeros_like(ids)
        v = self.emb_sess.run(None, feed)[0][0].astype(np.float64).mean(axis=0)
        n = np.linalg.norm(v)
        return (v / n if n else v).astype(np.float32)

    def ce(self, question, texts):
        np = self.np
        if not texts:
            return []
        enc = self.ce_tok.encode_batch([(question, t) for t in texts])
        feed = {"input_ids": np.array([e.ids for e in enc], dtype=np.int64)}
        if "attention_mask" in self.ce_inputs:
            feed["attention_mask"] = np.array([e.attention_mask for e in enc], dtype=np.int64)
        if "token_type_ids" in self.ce_inputs:
            feed["token_type_ids"] = np.zeros_like(feed["input_ids"])
        logits = self.ce_sess.run(None, feed)[0]
        return [float(x) for x in logits.reshape(len(texts), -1)[:, 0]]


# ── the corpus index ─────────────────────────────────────────────────────────────────────────────────────────
class Index:
    """<dir>/manifest.json {schema, embedder, revision, model_sha256, files:{index.npz, texts.jsonl}} with the sha256 of
    each file; index.npz in the kg_vector format (keys "graph#id"); texts.jsonl one {"key","text"} per line."""

    def __init__(self, path, np, emb_name, emb_spec):
        self.path = path
        man = json.loads((path / "manifest.json").read_text(encoding="utf-8"))
        want = {"schema": INDEX_SCHEMA, "embedder": emb_name, "revision": emb_spec["revision"],
                "model_sha256": emb_spec["files"][emb_spec["onnx"]]}
        if {k: man.get(k) for k in want} != want or not isinstance(man.get("files"), dict) \
                or set(man["files"]) != {"index.npz", "texts.jsonl"}:
            raise Refused(f"index {path}: manifest does not match the pinned embedder")
        for fn, digest in man["files"].items():
            check_pin(path / fn, digest, f"index file {fn}")
        self.sha12 = hashlib.sha256((path / "manifest.json").read_bytes()).hexdigest()[:12]
        with np.load(path / "index.npz", allow_pickle=False) as z:
            meta = {k: str(z[k][()]) for k in ("schema_version", "model", "revision", "model_sha256")}
            keys, vectors = z["keys"], z["vectors"]
        if meta != {"schema_version": KG_VECTOR_INDEX, "model": emb_name, "revision": want["revision"],
                    "model_sha256": want["model_sha256"]} or keys.ndim != 1 or vectors.ndim != 2 \
                or vectors.shape != (len(keys), emb_spec["dim"]) or vectors.dtype != np.float32 \
                or not np.isfinite(vectors).all() or len(set(keys.tolist())) != len(keys):
            raise Refused(f"index {path}: index.npz out of format")
        if not all("#" in k for k in keys.tolist()):
            raise Refused(f"index {path}: key without graph#id")
        self.keys = [tuple(k.rsplit("#", 1)) for k in keys.tolist()]  # (graph, id): the id never has "#"
        self.np, self.vectors = np, vectors
        self.texts = {}
        with open(path / "texts.jsonl", encoding="utf-8") as f:
            for line in f:
                row = json.loads(line)
                if not isinstance(row, dict) or not isinstance(row.get("key"), str) \
                        or not isinstance(row.get("text"), str):
                    raise Refused(f"index {path}: texts.jsonl out of format")
                g, _, i = row["key"].rpartition("#")
                self.texts[(g, i)] = row["text"][:TEXT_MAX]

    def top(self, q, depth):
        np = self.np
        sims = self.vectors @ q
        order = np.argsort(-sims, kind="stable")[:depth]
        return [self.keys[i] for i in order.tolist()]


# ── the server ───────────────────────────────────────────────────────────────────────────────────────────────
class Server:
    def __init__(self, a, backend, index, model_label):
        self.a, self.backend, self.index, self.model_label = a, backend, index, model_label
        self.cv = threading.Condition()
        self.queue = collections.deque()
        self.running = False
        self.readers = threading.BoundedSemaphore(8)
        self.log_lock = threading.Lock()
        self.index_dir = pathlib.Path(a.index_dir) if a.index_dir else None
        self.index_real = self._index_real()
        self.reloading = False

    # the log: never the question, never the texts
    def log(self, rid, outcome, n_cand, queue_ms, total_ms):
        if not self.a.log_dir:
            return
        now = datetime.datetime.now(datetime.timezone.utc)
        row = {"ts": now.strftime("%Y-%m-%dT%H:%M:%S.") + f"{now.microsecond // 1000:03d}Z",
               "id": rid if isinstance(rid, str) and ID_RE.match(rid) else None, "outcome": outcome,
               "n_cand": int(n_cand), "queue_ms": int(queue_ms), "total_ms": int(total_ms)}
        path = pathlib.Path(self.a.log_dir) / f"requests-{now:%Y-%m-%d}.jsonl"
        try:
            with self.log_lock:
                new = not path.exists()
                fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW, 0o640)
                try:
                    os.write(fd, (json.dumps(row, separators=(",", ":")) + "\n").encode())
                finally:
                    os.close(fd)
                if new:
                    self._prune(now)
        except OSError as e:
            print(f"rerank: log write failed: {e}", file=sys.stderr)

    def _prune(self, now):
        cut = (now - datetime.timedelta(days=LOG_KEEP_DAYS)).strftime("%Y-%m-%d")
        for p in pathlib.Path(self.a.log_dir).glob("requests-*.jsonl"):
            if p.name[9:19] < cut:
                try:
                    p.unlink()
                except OSError:
                    pass

    # index hot swap: a new `current` is loaded aside and swapped only when it checks
    def _index_real(self):
        if not self.index_dir:
            return None
        cur = self.index_dir / "current"
        return os.path.realpath(cur) if cur.exists() else None

    def maybe_reload(self):
        real = self._index_real()
        if real == self.index_real or self.reloading or self.backend.np is None:
            return
        self.reloading = True

        def work():
            try:
                new = Index(pathlib.Path(real), self.backend.np, self.a.embedder, self.emb_spec) if real else None
                self.index, self.index_real = new, real
                print(f"rerank: index now {new.sha12 if new else None}", file=sys.stderr)
            except Exception as e:  # noqa: BLE001 -- a broken new index keeps the old one
                self.index_real = real
                print(f"rerank: new index refused, keeping the old one: {e}", file=sys.stderr)
            finally:
                self.reloading = False
        threading.Thread(target=work, daemon=True).start()

    @staticmethod
    def send(conn, msg):
        data = json.dumps(msg, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode("utf-8") + b"\n"
        try:
            conn.settimeout(2.0)
            conn.sendall(data)
        except OSError:
            pass
        finally:
            try:
                conn.close()
            except OSError:
                pass

    def read_line(self, conn):
        """(bytes of the line, or None when too large/closed). The read budget is ONE wall clock for the whole line
        (a client that trickles a byte at a time does not renew it); past it, socket.timeout."""
        end_at = time.monotonic() + self.a.read_timeout
        limit = self.a.max_request_kib * 1024
        buf = bytearray()
        while True:
            left = end_at - time.monotonic()
            if left <= 0:
                raise socket.timeout("read budget")
            conn.settimeout(left)
            chunk = conn.recv(65536)
            if not chunk:
                return None, "closed"
            buf += chunk
            end = buf.find(b"\n")
            if end >= 0:
                if end > limit:
                    return None, "too_large"
                return bytes(buf[:end]), None
            if len(buf) > limit:
                return None, "too_large"

    def validate(self, raw):
        """(request dict, None) or (rid, error code)."""
        try:
            msg = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, ValueError, RecursionError):
            return None, "bad_request"
        if not isinstance(msg, dict):
            return None, "bad_request"
        rid = msg.get("id") if isinstance(msg.get("id"), str) and ID_RE.match(msg.get("id")) else None
        if type(msg.get("v")) is not int:
            return rid, "bad_request"
        if msg["v"] != PROTOCOL:
            return rid, "version"
        if rid is None:
            return None, "bad_request"
        if msg.get("op") == "ping":
            return msg, None
        if msg.get("op") != "rerank":
            return rid, "bad_request"
        q, top, dl, cands = msg.get("question"), msg.get("top"), msg.get("deadline_ms"), msg.get("candidates")
        if not isinstance(q, str) or not q.strip() or len(q) > QUESTION_MAX:
            return rid, "bad_request"
        if type(top) is not int or not 1 <= top <= self.a.ce_depth:
            return rid, "bad_request"
        if type(dl) is not int or not 1 <= dl <= DEADLINE_MAX_MS:
            return rid, "bad_request"
        if not isinstance(cands, list) or len(cands) > CAND_MAX:
            return rid, "bad_request"
        seen = set()
        for c in cands:
            if not isinstance(c, dict) or not all(isinstance(c.get(k), str) for k in ("id", "graph", "text")) \
                    or not c["id"] or len(c["id"]) > FIELD_MAX or len(c["graph"]) > FIELD_MAX:
                return rid, "bad_request"
            key = (c["graph"], c["id"])
            if key in seen:
                return rid, "bad_request"
            seen.add(key)
        return msg, None

    def handle(self, conn, t0):
        rid, n_cand = None, 0
        try:
            raw, err = self.read_line(conn)
            if err == "closed":
                conn.close()
                return
            if err:
                self.log(None, err, 0, 0, (time.monotonic() - t0) * 1000)
                return self.send(conn, {"v": PROTOCOL, "id": None, "ok": False, "error": err})
            req, err = self.validate(raw)
            if err:
                self.log(req, err, 0, 0, (time.monotonic() - t0) * 1000)
                return self.send(conn, {"v": PROTOCOL, "id": req, "ok": False, "error": err})
            rid = req["id"]
            if req["op"] == "ping":
                return self.send(conn, {"v": PROTOCOL, "id": rid, "ok": True, "ready": self._worker_alive(), "server": SELF_SHA[:12],
                                        "model": self.model_label, "index": self.index.sha12 if self.index else None})
            n_cand = len(req["candidates"])
            with self.cv:
                if len(self.queue) + (1 if self.running else 0) >= 1 + self.a.queue_max:
                    busy = True
                else:
                    busy = False
                    self.queue.append((conn, req, t0))
                    self.cv.notify()
            if busy:
                self.log(rid, "busy", n_cand, 0, (time.monotonic() - t0) * 1000)
                self.send(conn, {"v": PROTOCOL, "id": rid, "ok": False, "error": "busy"})
        except socket.timeout:
            self.log(rid, "bad_request", n_cand, 0, (time.monotonic() - t0) * 1000)
            self.send(conn, {"v": PROTOCOL, "id": rid, "ok": False, "error": "bad_request"})
        except Exception as e:  # noqa: BLE001 -- a reader never takes the server down
            print(f"rerank: reader error: {type(e).__name__}: {e}", file=sys.stderr)
            self.send(conn, {"v": PROTOCOL, "id": rid, "ok": False, "error": "internal"})
        finally:
            self.readers.release()

    def rank(self, req):
        """(ranked list, timing)."""
        b, t = self.backend, {}
        s = time.monotonic()
        client = [(c["graph"], c["id"]) for c in req["candidates"]]
        texts = {(c["graph"], c["id"]): c["text"][:TEXT_MAX] for c in req["candidates"]}
        idx = self.index
        vec = []
        if idx is not None:
            q = b.embed_question(req["question"])
            vec = idx.top(q, self.a.rrf_depth)
        t["embed"] = int((time.monotonic() - s) * 1000)
        score = {}
        for lst in (client[: self.a.rrf_depth], vec):
            for r, k in enumerate(lst, 1):
                score[k] = score.get(k, 0.0) + 1.0 / (RRF_K + r)
        pos = {k: i for i, k in enumerate(client)}
        vpos = {k: i for i, k in enumerate(vec)}
        fused = sorted(score, key=lambda k: (-score[k], pos.get(k, CAND_MAX + vpos.get(k, 0))))
        picked = []
        for k in fused:
            text = texts.get(k)
            src = "client"
            if text is None and idx is not None:
                text, src = idx.texts.get(k), "index"
            if text:
                picked.append((k, text, src))
            if len(picked) >= self.a.ce_depth:
                break
        s = time.monotonic()
        scores = b.ce(req["question"], [p[1] for p in picked])
        t["ce"] = int((time.monotonic() - s) * 1000)
        if len(scores) != len(picked) or not all(math.isfinite(x) for x in scores):
            raise RuntimeError("cross-encoder returned a non-finite or short score list")
        order = sorted(range(len(picked)), key=lambda i: -scores[i])[: req["top"]]
        return [{"id": picked[i][0][1], "graph": picked[i][0][0], "ce": round(scores[i], 4), "from": picked[i][2]}
                for i in order], t

    def _worker_alive(self):
        t = getattr(self, "worker_thread", None)
        return t is None or t.is_alive()

    def worker(self):
        """The only worker. Anything that escapes a request (a reload thread that does not start, an error in the
        log or in the queue) ends the PROCESS, so Restart=on-failure acts: a dead worker behind a live accept loop
        would queue two requests forever and answer busy to the rest while ping said ready."""
        try:
            self._work()
        except BaseException as e:  # noqa: BLE001
            print(f"rerank: worker died: {type(e).__name__}: {e}", file=sys.stderr, flush=True)
            os._exit(70)

    def _work(self):
        while True:
            with self.cv:
                while not self.queue:
                    self.cv.wait()
                conn, req, t0 = self.queue.popleft()
                self.running = True
            rid, n = req["id"], len(req["candidates"])
            queue_ms = (time.monotonic() - t0) * 1000
            try:
                if queue_ms >= req["deadline_ms"]:
                    total = (time.monotonic() - t0) * 1000
                    self.log(rid, "deadline", n, queue_ms, max(total, DEADLINE_LOG_MS))
                    self.send(conn, {"v": PROTOCOL, "id": rid, "ok": False, "error": "deadline"})
                    continue
                try:
                    ranked, timing = self.rank(req)
                    total = (time.monotonic() - t0) * 1000
                    timing.update(queue=int(queue_ms), total=int(total))
                    resp = {"v": PROTOCOL, "id": rid, "ok": True, "ranked": ranked, "timing_ms": timing,
                            "index": self.index.sha12 if self.index else None, "server": SELF_SHA[:12]}
                    if len(json.dumps(resp, ensure_ascii=False, separators=(",", ":"))) + 1 \
                            > self.a.max_response_kib * 1024:
                        raise RuntimeError("response over the cap")
                    self.send(conn, resp)
                    self.log(rid, "ok", n, queue_ms, (time.monotonic() - t0) * 1000)
                except Exception as e:  # noqa: BLE001
                    print(f"rerank: internal error: {type(e).__name__}: {e}", file=sys.stderr)
                    self.send(conn, {"v": PROTOCOL, "id": rid, "ok": False, "error": "internal"})
                    self.log(rid, "internal", n, queue_ms, (time.monotonic() - t0) * 1000)
            finally:
                with self.cv:
                    self.running = False
                self.maybe_reload()

    def serve(self, lsock):
        self.worker_thread = threading.Thread(target=self.worker, daemon=True)
        self.worker_thread.start()
        while True:
            conn, _ = lsock.accept()
            t0 = time.monotonic()
            if not self.readers.acquire(blocking=False):
                self.log(None, "busy", 0, 0, 0)
                self.send(conn, {"v": PROTOCOL, "id": None, "ok": False, "error": "busy"})
                continue
            threading.Thread(target=self.handle, args=(conn, t0), daemon=True).start()


def sd_notify(msg):
    addr = os.environ.get("NOTIFY_SOCKET")
    if not addr:
        return False
    if addr.startswith("@"):
        addr = "\0" + addr[1:]
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    try:
        s.connect(addr)
        s.sendall(msg.encode())
        return True
    finally:
        s.close()


def listen_socket(a):
    if os.environ.get("LISTEN_FDS") and os.environ.get("LISTEN_PID") == str(os.getpid()):
        if os.environ["LISTEN_FDS"] != "1":
            raise Refused("expected exactly one socket from systemd (LISTEN_FDS=1)")
        s = socket.socket(fileno=3)
        if s.family != socket.AF_UNIX or s.type != socket.SOCK_STREAM:
            raise Refused("the systemd socket is not AF_UNIX stream")
        return s
    if not a.socket:
        raise Refused("no socket: run under onion-vps-rerank.socket (LISTEN_FDS) or pass --socket PATH")
    p = pathlib.Path(a.socket)
    if p.exists() or p.is_symlink():
        raise Refused(f"{p} already exists")
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    old = os.umask(0o177)
    try:
        s.bind(str(p))
    finally:
        os.umask(old)
    os.chmod(p, 0o660)
    s.listen(8)
    return s


def rss_mb():
    with open("/proc/self/status", encoding="ascii") as f:
        for line in f:
            if line.startswith("VmRSS:"):
                return int(line.split()[1]) / 1024
    return 0.0


def main(argv=None):
    ap = argparse.ArgumentParser(description="onion-vps-rerank (protocol v1, Unix socket only)")
    ap.add_argument("--socket", help="bind this path (tests); in production the socket comes from systemd")
    ap.add_argument("--models", required=True, help="dir with <ce> and <embedder>/<revision>")
    ap.add_argument("--ce", required=True, help="<dir name>@<rev12> under --models")
    ap.add_argument("--ce-sha256", required=True)
    ap.add_argument("--ce-tokenizer-sha256", required=True)
    ap.add_argument("--embedder", required=True)
    ap.add_argument("--kg-vector", required=True, help="the vendored kg_vector.py (MODELS pins, read by AST)")
    ap.add_argument("--index-dir")
    ap.add_argument("--log-dir")
    ap.add_argument("--intra-op", type=int, default=2)
    ap.add_argument("--workers", type=int, default=1, choices=[1])
    ap.add_argument("--queue-max", type=int, default=2)
    ap.add_argument("--ce-depth", type=int, default=10)
    ap.add_argument("--rrf-depth", type=int, default=100)
    ap.add_argument("--max-request-kib", type=int, default=256)
    ap.add_argument("--max-response-kib", type=int, default=64)
    ap.add_argument("--max-rss-mb", type=int, default=1740)
    ap.add_argument("--read-timeout", type=float, default=2.0)
    ap.add_argument("--fake-model", action="store_true", help="test backend: protocol only, no onnxruntime")
    ap.add_argument("--fake-delay-ms", type=int, default=0)
    a = ap.parse_args(argv)
    try:
        if os.geteuid() == 0:
            raise Refused("refusing to run as root")
        models = pathlib.Path(a.models)
        ce_dir = models / a.ce
        # 1. pins, before anything loads
        check_pin(ce_dir / CE_FILE, a.ce_sha256, "cross-encoder")
        check_pin(ce_dir / CE_TOKENIZER, a.ce_tokenizer_sha256, "cross-encoder tokenizer")
        emb_spec = embedder_pins(a.kg_vector, a.embedder)
        emb_dir = models / a.embedder / emb_spec["revision"]
        if not a.fake_model:
            for fn, digest in emb_spec["files"].items():
                check_pin(emb_dir / fn, digest, f"embedder {fn}")
        # 2. load
        t = time.monotonic()
        backend = FakeBackend(a.fake_delay_ms) if a.fake_model else RealBackend(ce_dir, emb_dir, emb_spec, a.intra_op)
        index = None
        if a.index_dir and (pathlib.Path(a.index_dir) / "current").exists():
            if backend.np is None:
                raise Refused("an index needs the real backend")
            index = Index(pathlib.Path(os.path.realpath(pathlib.Path(a.index_dir) / "current")), backend.np,
                          a.embedder, emb_spec)
        lsock = listen_socket(a)
        srv = Server(a, backend, index, f"fake:{a.ce}" if a.fake_model else a.ce)
        srv.emb_spec = emb_spec
        # 3. warm-up, 4. RSS
        srv.rank({"question": WARMUP_Q, "top": 1, "candidates": [{"graph": "warmup", "id": "W", "text": WARMUP_Q}]})
        rss = rss_mb()
        if rss > a.max_rss_mb:
            raise Refused(f"RSS after warm-up {rss:.0f} MB > {a.max_rss_mb} MB")
    except Refused as e:
        print(f"rerank: REFUSED: {e}", file=sys.stderr)
        return 2
    print(f"rerank: ready in {time.monotonic() - t:.1f}s, rss {rss:.0f} MB, server {SELF_SHA[:12]}, "
          f"index {index.sha12 if index else None}, fake={a.fake_model}", file=sys.stderr)
    sd_notify(f"READY=1\nSTATUS=ready, index {index.sha12 if index else 'none'}")
    try:
        srv.serve(lsock)
    except KeyboardInterrupt:
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
