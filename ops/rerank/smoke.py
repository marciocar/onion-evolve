#!/usr/bin/env python3
"""Smoke of onion-vps-rerank WITH the real models (run it under ops/load-lease.sh; it is not in the bench).

It builds a small index in the server's format (kg_vector index.npz + texts.jsonl + manifest), starts the real server
on a temp socket with the pinned models, and proves: READY=1 with the index; the question embedding equal to
kg_vector.Embedder's (cosine ≥ 0.9999, when kg_vector imports in this interpreter); the relevant node first even when
the client sent it last; an index-only node reached through the vector arm; latency of N requests; the RSS; and,
with --kg-ask, the real kg_ask client answering through the socket (retrieval "rerank").

  ops/load-lease.sh run -- <venv>/bin/python -I -B ops/rerank/smoke.py --models-ce DIR --models-emb DIR [--kg-ask PATH --kg-root DIR]
Prints OK/FALHA lines, the measures, and n_fail=N. Exit 0 all passed · 1 some failed.
"""
import argparse
import hashlib
import json
import math
import os
import pathlib
import socket
import statistics
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import server  # noqa: E402

KG_VECTOR = HERE.parent.parent / "vendor" / "kg-ssot" / "tools" / "kg_vector.py"
EMB = "paraphrase-multilingual-minilm-l12-v2"
CE_SHA = "1825907d6c1a9001ff78124780bbde20a614a8c3df3b63409cf3c72c6fe5c8b4"
CE_TOK_SHA = "62c24cdc13d4c9952d63718d6c9fa4c287974249e16b7ade6d5a85e7bbb75626"
CE = "mmarco-mMiniLMv2-L12-H384-v1@1427fd652930"
NODES = [
    ("D_RERANK", "O maestro decidiu subir um serviço residente de reordenação com cross-encoder para o kg_ask."),
    ("D_BACKUP", "O backup offsite do cofre roda todo dia por cron e grava um alarme local na falha."),
    ("D_LOGIN", "Os aplicativos entram pelo Logto com OIDC e o Grana.ai usa o mesmo provedor de identidade."),
    ("D_STT", "A transcrição de reuniões roda em lote na VPS com o Parakeet int8, sem rede de saída."),
    ("D_DNS", "O domínio do TicketAi aponta para a VPS e o proxy Caddy emite o certificado TLS."),
    ("D_PALESTRA", "A palestra de dezembro não adia nenhum card; a vaga livre puxa o próximo da fila."),
] + [(f"D_FILL{i}", f"Nota de preenchimento número {i} sobre assuntos variados da operação do dia a dia.")
     for i in range(30)]
INDEX_ONLY = ("D_SEGREDO", "A rotação das chaves de API ficou parada por ordem do maestro até nova decisão.")
FAILS = []


def check(name, cond, detail=""):
    print(("OK    " if cond else "FALHA ") + name + ("" if cond else f"  ({detail})"))
    if not cond:
        FAILS.append(name)


def build_index(tmp, models_root, np):
    spec = server.embedder_pins(KG_VECTOR, EMB)
    be = server.RealBackend.__new__(server.RealBackend)
    import onnxruntime as ort
    import tokenizers
    emb_dir = models_root / EMB / spec["revision"]
    be.np = np
    o = ort.SessionOptions()
    o.intra_op_num_threads = 2
    o.log_severity_level = 3
    be.emb_sess = ort.InferenceSession(str(emb_dir / spec["onnx"]), o, providers=["CPUExecutionProvider"])
    be.emb_inputs = {i.name for i in be.emb_sess.get_inputs()}
    be.emb_tok = tokenizers.Tokenizer.from_file(str(emb_dir / "tokenizer.json"))
    be.emb_tok.enable_truncation(max_length=spec["max_tokens"], direction="right")
    be.emb_tok.no_padding()
    nodes = NODES + [INDEX_ONLY]
    vecs = np.stack([be.embed_question(t) for _i, t in nodes])
    d = tmp / "index" / "v1"
    d.mkdir(parents=True)
    keys = [f"docs/smoke.kg.yaml#{i}" for i, _t in nodes]
    with open(d / "index.npz", "wb") as f:
        np.savez(f, schema_version=np.array(server.KG_VECTOR_INDEX), model=np.array(EMB),
                 revision=np.array(spec["revision"]), model_sha256=np.array(spec["files"][spec["onnx"]]),
                 keys=np.array(keys, dtype=str), shas=np.array([hashlib.sha256(t.encode()).hexdigest() for _i, t in nodes],
                                                                dtype=str), vectors=vecs.astype(np.float32))
    with open(d / "texts.jsonl", "w", encoding="utf-8") as f:
        for k, (_i, t) in zip(keys, nodes):
            f.write(json.dumps({"key": k, "text": t}, ensure_ascii=False) + "\n")
    man = {"schema": server.INDEX_SCHEMA, "embedder": EMB, "revision": spec["revision"],
           "model_sha256": spec["files"][spec["onnx"]],
           "files": {fn: server.sha256_file(d / fn) for fn in ("index.npz", "texts.jsonl")}}
    (d / "manifest.json").write_text(json.dumps(man), encoding="utf-8")
    os.symlink("v1", tmp / "index" / "current")
    return be, spec, keys, vecs


def ask(sock, question, cands, rid):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(30)
    s.connect(str(sock))
    s.sendall((json.dumps({"v": 1, "op": "rerank", "id": rid, "deadline_ms": 2900, "question": question, "top": 10,
                           "candidates": cands}, ensure_ascii=False) + "\n").encode())
    buf = b""
    while not buf.endswith(b"\n"):
        c = s.recv(65536)
        if not c:
            break
        buf += c
    s.close()
    return json.loads(buf)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--models-ce", required=True, help="dir with onnx/model_qint8_avx512_vnni.onnx and tokenizer.json")
    ap.add_argument("--models-emb", required=True, help="kg_vector model base (<base>/<name>/<revision>/)")
    ap.add_argument("--kg-ask", help="the kg_ask.py of kg-ssot (client end to end)")
    ap.add_argument("--kg-root", help="--root for kg_ask")
    ap.add_argument("--kg-question", default="qual o teto da fila de PRs do core?",
                    help="a question the BM25F of --kg-root answers (an abstention never calls the service)")
    ap.add_argument("--n", type=int, default=20)
    a = ap.parse_args(argv)
    import numpy as np
    with tempfile.TemporaryDirectory(prefix="rerank-smoke-") as td:
        tmp = pathlib.Path(td)
        models = tmp / "models"
        (models / EMB).mkdir(parents=True)
        os.symlink(pathlib.Path(a.models_ce).resolve(), models / CE)
        spec = server.embedder_pins(KG_VECTOR, EMB)
        os.symlink((pathlib.Path(a.models_emb) / EMB / spec["revision"]).resolve(), models / EMB / spec["revision"])
        be, spec, idx_keys, idx_vecs = build_index(tmp, models, np)
        # parity with kg_vector.Embedder (the vendored one), when it imports here
        try:
            sys.path.insert(0, str(KG_VECTOR.parent))
            import kg_vector
            ref = kg_vector.Embedder(EMB, str(models))
            q = "qual foi a decisão sobre o reordenador?"
            cos = float(np.dot(ref.embed([q])[0], be.embed_question(q)))
            check(f"embedding igual ao kg_vector.Embedder (cos {cos:.7f})", cos >= 0.9999, cos)
        except ImportError as e:
            print(f"NÃO MEDIDO paridade com kg_vector ({e})")
        sock, notify = tmp / "r.sock", tmp / "n.sock"
        n = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        n.bind(str(notify))
        n.settimeout(180)
        logd = tmp / "log"
        logd.mkdir()
        t0 = time.monotonic()
        p = subprocess.Popen([sys.executable, "-I", "-B", str(HERE / "server.py"), "--socket", str(sock),
                              "--models", str(models), "--ce", CE, "--ce-sha256", CE_SHA, "--ce-tokenizer-sha256", CE_TOK_SHA,
                              "--embedder", EMB, "--kg-vector", str(KG_VECTOR), "--index-dir", str(tmp / "index"),
                              "--log-dir", str(logd), "--intra-op", "2"],
                             env=dict(os.environ, NOTIFY_SOCKET=str(notify), OMP_NUM_THREADS="2"),
                             stderr=subprocess.PIPE, text=True)
        try:
            try:
                ready = n.recv(4096).decode()
            except socket.timeout:
                ready = ""
            load_s = time.monotonic() - t0
            check(f"READY=1 com o modelo real e o índice ({load_s:.1f} s)", ready.startswith("READY=1")
                  and "index" in ready and "none" not in ready, ready or p.stderr.read()[-500:])
            # The client sends a short list (the five other D_ nodes and three fillers), the relevant one LAST, in 9th:
            # inside --ce-depth 10 and low enough in the lexical list that the RRF alone does not put it first (the
            # control below measures that). D_SEGREDO and the other fillers live only in the index. With every node in
            # both lists, RRF (k 60) puts any index-only item below all client items and the last client item past
            # --ce-depth, so the fixture would test RRF, not the cross-encoder.
            cands = [{"id": i, "graph": "docs/smoke.kg.yaml", "text": t} for i, t in NODES[1:9]]
            cands.append({"id": "D_RERANK", "graph": "docs/smoke.kg.yaml", "text": NODES[0][1]})  # relevant one LAST
            q1 = "qual foi a decisão sobre o serviço de reordenação do kg_ask?"
            # Control (round 2 refuter): D_RERANK is near the top of the vector arm, so the RRF alone may already put
            # it first, and a cross-encoder that scores everything alike would pass «sobe para 1º». The proof that the
            # CE reorders is that the reply order differs from the RRF order of the same picked items, with distinct
            # scores; a constant CE returns the RRF order (the sort is stable).
            vec_order = [idx_keys[i] for i in np.argsort(-(idx_vecs @ be.embed_question(q1)), kind="stable")]
            rrf = {}
            for lst in ([f"{c['graph']}#{c['id']}" for c in cands], vec_order):
                for r, k in enumerate(lst, 1):
                    rrf[k] = rrf.get(k, 0.0) + 1.0 / (server.RRF_K + r)
            rrf_order = [k.rpartition("#")[2] for k in sorted(rrf, key=lambda k: -rrf[k])]
            m = ask(sock, q1, cands, "s1")
            check("o nó relevante sobe para 1º (o cliente o mandou por último)",
                  m.get("ok") and m["ranked"][0]["id"] == "D_RERANK" and all(math.isfinite(r["ce"]) for r in m["ranked"]), m)
            got = [r["id"] for r in m.get("ranked") or []]
            check("o CE reordena: a resposta difere da ordem do RRF e as notas não são iguais",
                  got != [k for k in rrf_order if k in got] and len({r["ce"] for r in m.get("ranked") or []}) > 1,
                  (got, rrf_order[:len(got)]))
            m = ask(sock, "a rotação das chaves de API está parada?", cands, "s2")
            check("o braço vetorial traz o nó que só o índice tem (from index)",
                  m.get("ok") and any(r["id"] == "D_SEGREDO" and r["from"] == "index" for r in m["ranked"]), m)
            lat = []
            for i in range(a.n):
                t = time.monotonic()
                m = ask(sock, f"pergunta {i}: quem decidiu o login pelo Logto?", cands, f"l{i}")
                lat.append((time.monotonic() - t) * 1000)
                assert m.get("ok"), m
            lat.sort()
            p95 = lat[max(0, math.ceil(0.95 * len(lat)) - 1)]
            print(f"MEDIDA latência n={len(lat)} p50={statistics.median(lat):.0f} ms p95={p95:.0f} ms max={lat[-1]:.0f} ms "
                  f"(sem CPUQuota; load {os.getloadavg()[0]:.1f})")
            check("p95 do smoke ≤ 3000 ms", p95 <= 3000, p95)
            rss = 0
            with open(f"/proc/{p.pid}/status") as f:
                for line in f:
                    if line.startswith("VmHWM:"):
                        rss = int(line.split()[1]) / 1024
            print(f"MEDIDA pico de RSS do servidor {rss:.0f} MB")
            check("pico de RSS ≤ 1740 MB", rss <= 1740, rss)
            if a.kg_ask:
                env = dict(os.environ, KG_ASK_RERANK_SOCKET=str(sock))
                r = subprocess.run([sys.executable, "-I", "-B", a.kg_ask, "--root", a.kg_root or ".", "--format", "json",
                                    "--", a.kg_question],
                                   env=env, capture_output=True, text=True, timeout=300)
                try:
                    j = json.loads(r.stdout)
                except ValueError:
                    j = {}
                st = (j.get("rerank") or {}).get("status")
                if st == "skipped":  # BM25F abstained (rc 1): the service was never called, so nothing was measured
                    print(f"NÃO MEDIDO kg_ask pelo socket: o BM25F se absteve (rc {r.returncode}); troque --kg-question")
                    FAILS.append("kg_ask skipped")
                else:
                    check(f"kg_ask real pelo socket: retrieval {j.get('retrieval')}, status {st}",
                          j.get("retrieval") == "rerank" and st == "ok", (r.returncode, r.stderr[-300:], j.get("rerank")))
            lines = [json.loads(x) for f in logd.glob("*.jsonl") for x in f.read_text().splitlines()]
            check("log do smoke só com as seis chaves", lines and all(set(x) == {"ts", "id", "outcome", "n_cand", "queue_ms",
                                                                                 "total_ms"} for x in lines))
        finally:
            p.terminate()
            p.wait(10)
            n.close()
    print(f"n_fail={len(FAILS)}")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
