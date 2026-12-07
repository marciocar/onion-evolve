#!/usr/bin/env python3
"""Bancada da TOPOLOGIA do provider kg (SAC-853): um grafo por repo (T1) x armazém particionado por card (T2).

Usa o kg_store vendorizado (VersionedStore) e os cards REAIS do Linear (item.list + item.read já baixados).
Mede: (1) item.list agregado; (2) latência de escrita por topologia; (3) taxa de recusa por sha numa
reprodução com processos reais da janela mais densa do traço real de 7 dias, e a análise do traço inteiro.

uso: topo-bench.py <worktree> <scratch> <modo> ...
  modos: list (item.list e escrita, no processo) · build <repo|card> <raiz> · touch1 <repo|card> <raiz> <KEY> <repo>
         list1 <repo|card> <raiz> · trace <epoch-inicio> · analyze [L_s ...] · replay <janela_s> [repo|card]
  insumo em <scratch> (NUNCA versionado: texto de card do provedor): all.json (`tm.sh item.list --limit 500`),
  allarch.json (idem com --include-archived, via KGB_ALL), reads/<KEY>.json (`tm.sh item.read <KEY>`).
"""
import datetime as dt
import glob
import json
import multiprocessing as mp
import os
import re
import statistics
import sys
import tempfile
import time

WT, S, MODE = sys.argv[1], sys.argv[2], sys.argv[3]
sys.path.insert(0, os.path.join(WT, "vendor", "kg-ssot", "tools"))
import kg_store  # noqa: E402
import yaml  # noqa: E402

BOARD = "TASKS_BOARD"
STATUS = {"completed": "done", "canceled": "superseded"}


def cards():
    allj = json.load(open(f"{S}/" + os.environ.get("KGB_ALL", "all.json")))["issues"]
    reads = {os.path.basename(f)[:-5]: json.load(open(f)) for f in glob.glob(f"{S}/reads/*.json")}
    out = []
    for i in allj:
        r = reads.get(i["identifier"], {})
        out.append({"key": i["identifier"], "title": i["title"], "state": i["state"]["name"],
                    "stype": i["state"]["type"], "desc": r.get("description") or "",
                    "comments": [{"at": c["createdAt"], "body": c["body"]} for c in r.get("comments", [])],
                    "repo": repo_of(i["title"])})
    return out


def repo_of(title):
    m = re.match(r"\s*\[([^\]·/]+)", title)
    return m.group(1).strip().lower() if m else "core"


def node(c):
    n = {"id": "TASK_" + c["key"].replace("-", "_"), "node_type": "artifact", "plane": "DEV",
         "status": STATUS.get(c["stype"], "open"), "impact": 3, "confidence": 0.5, "label": c["title"]}
    if c["desc"]:
        n["narrative"] = c["desc"]
    n["x_task"] = {"key": c["key"], "state": c["state"], "comments": c["comments"], "history": []}
    return n


def graph(cs, gid):
    return {"meta": {"schema_version": "1", "id": gid, "title": "Tarefas"},
            "nodes": [{"id": BOARD, "node_type": "entity", "plane": "DEV", "status": "open", "impact": 3,
                       "confidence": 0.5, "label": "Quadro"}] + [node(c) for c in cs],
            "edges": [{"from": "TASK_" + c["key"].replace("-", "_"), "to": BOARD, "edge_type": "TRACES_TO"}
                      for c in cs]}


def dump(d):
    return yaml.safe_dump(d, allow_unicode=True, sort_keys=False, width=1000)


def build(root, topo, cs):
    st = kg_store.VersionedStore(root, init=True)
    if topo == "repo":
        byrepo = {}
        for c in cs:
            byrepo.setdefault(c["repo"], []).append(c)
        for r, group in byrepo.items():
            name = re.sub(r"[^a-z0-9-]", "-", r) + ".kg.yaml"
            res = st.write_many({name: dump(graph(group, "tasks-" + name[:-8]))}) if False else \
                st.write(name, dump(graph(group, "tasks-" + name[:-8])))
            assert res["written"], res
    else:
        changes = [(f"cards/{c['key'].lower()}.kg.yaml", dump(graph([c], "card-" + c["key"].lower()))) for c in cs]
        res = st.write_many(changes)
        assert res.get("written", False) or all(r.get("written") for r in res.get("results", {}).values()), str(res)[:600]
    return st


def item_list(root):
    """O que o item.list faz: lê todos os grafos de tarefa do armazém e projeta os cards abertos."""
    st = kg_store.VersionedStore(root)
    out = []
    for name in st.list():
        d = yaml.load(st.read(name), Loader=getattr(yaml, "CSafeLoader", yaml.SafeLoader))
        out += [n for n in d["nodes"] if "x_task" in n and n["status"] == "open"]
    return out


def name_for(topo, c):
    return (re.sub(r"[^a-z0-9-]", "-", c["repo"]) + ".kg.yaml") if topo == "repo" else \
        f"cards/{c['key'].lower()}.kg.yaml"


def touch(root, topo, key, repo, tag, hold=0.0):
    """Uma escrita como o adapter faria: lê, muda o card (comentário), grava com o sha lido. Sem retry."""
    st = kg_store.VersionedStore(root)
    name = name_for(topo, {"key": key, "repo": repo})
    t0 = time.time()
    text = st.read(name)
    sha = kg_store.sha256(text)
    d = yaml.load(text, Loader=getattr(yaml, "CSafeLoader", yaml.SafeLoader))
    nid = "TASK_" + key.replace("-", "_")
    n = next(x for x in d["nodes"] if x["id"] == nid)
    n["x_task"]["comments"].append({"at": tag, "body": "replay " + tag})
    if hold:
        time.sleep(hold)
    res = st.write(name, dump(d), message="replay", expected_sha256=sha)
    return {"key": key, "written": res["written"], "reason": res["reason"], "lat": time.time() - t0}


T0 = [0.0]


def _worker(a):
    delay, args = a
    time.sleep(max(0.0, T0[0] + delay - time.time()))
    return touch(*args)


def main():
    cs = cards()
    if MODE == "list":
        for topo in ("repo", "card"):
            for subset_name, subset in (("ativos", [c for c in cs]),):
                root = tempfile.mkdtemp(prefix=f"kgtopo-{topo}-")
                t0 = time.time(); build(root, topo, subset); tb = time.time() - t0
                ts = []
                for _ in range(5):
                    t0 = time.time(); n = len(item_list(root)); ts.append(time.time() - t0)
                print(json.dumps({"topo": topo, "cards": len(subset), "open": n, "build_s": round(tb, 2),
                                  "list_s_median": round(statistics.median(ts), 3), "list_s": [round(x, 3) for x in ts]}))
                # latência de uma escrita (comentário) num card do core, 5 medidas
                core = [c for c in subset if c["repo"] == "core"][:5]
                lats = [touch(root, topo, c["key"], c["repo"], f"lat{i}")["lat"] for i, c in enumerate(core)]
                print(json.dumps({"topo": topo, "write_s_median": round(statistics.median(lats), 3),
                                  "write_s": [round(x, 3) for x in lats]}))
    elif MODE == "replay":
        # janela real mais densa: eventos do traço (ts, key, repo, kind), reproduzidos 1:1 em processos reais
        trace = json.load(open(f"{S}/trace.json"))
        win = float(sys.argv[4]) if len(sys.argv) > 4 else 600
        known = {c["key"]: c for c in cs}
        trace = [e for e in trace if e[1] in known]
        best, bi = 0, 0
        j = 0
        for i in range(len(trace)):
            while trace[i][0] - trace[j][0] > win:
                j += 1
            if i - j + 1 > best:
                best, bi = i - j + 1, j
        ev = trace[bi:bi + best]
        t_start = ev[0][0]
        print(json.dumps({"window_s": win, "events": len(ev), "from": dt.datetime.fromtimestamp(t_start, dt.timezone.utc).isoformat(),
                          "cards": len({e[1] for e in ev})}))
        for topo in (sys.argv[5:6] or ["repo", "card"]):
            root = tempfile.mkdtemp(prefix=f"kgreplay-{topo}-")
            build(root, topo, cs)
            # o mesmo card nunca é escrito por dois processos ao mesmo tempo (um card = uma sessão dona, I3):
            # eventos do mesmo card dentro de 3 s do anterior são a mesma sessão em cadeia, e seguem em série
            jobs = [((e[0] - t_start), (root, topo, e[1], known[e[1]]["repo"], f"{topo}-{k}")) for k, e in enumerate(ev)]
            t0 = time.time(); T0[0] = t0 + 1.0
            with mp.get_context('fork').Pool(min(32, len(jobs))) as pool:
                res = pool.map(_worker, jobs, chunksize=1)
            refused = [r for r in res if not r["written"]]
            print(json.dumps({"topo": topo, "writes": len(res), "conflicts": sum(r["reason"] == "conflict" for r in refused),
                              "other_refusals": sum(r["reason"] != "conflict" for r in refused),
                              "rate": round(len(refused) / len(res), 4), "lat_median": round(statistics.median(r["lat"] for r in res), 3),
                              "lat_max": round(max(r["lat"] for r in res), 3), "wall_s": round(time.time() - t0, 1)}))


if __name__ == "__main__" and MODE in ("list", "replay"):
    main()


if MODE == "build":
    _r = sys.argv[5]; build(_r, sys.argv[4], cards()); print(_r)
elif MODE == "touch1":
    print(json.dumps(touch(sys.argv[5], sys.argv[4], sys.argv[6], sys.argv[7], "p")))
elif MODE == "list1":
    t0 = time.time(); n = len(item_list(sys.argv[5])); print(json.dumps({"open": n, "s": round(time.time() - t0, 3)}))
elif MODE == "trace":
    # o traço real de escritas: criação, comentários e atividade de cada card lido por `tm.sh item.read` em <S>/reads
    ev = []
    for fn in glob.glob(f"{S}/reads/*.json"):
        d = json.load(open(fn))
        P = lambda s: dt.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()  # noqa: E731
        r = repo_of(d["title"])
        ev += [(P(d["createdAt"]), d["identifier"], r, "create")]
        ev += [(P(c["createdAt"]), d["identifier"], r, "comment") for c in d["comments"]]
        ev += [(P(a["createdAt"]), d["identifier"], r, "activity") for a in d["activity"]]
    lo = float(sys.argv[4])  # epoch do início da janela (7 dias)
    ev = sorted(e for e in ev if e[0] >= lo)
    json.dump(ev, open(f"{S}/trace.json", "w"))
    print(json.dumps({"events": len(ev)}))
elif MODE == "analyze":
    # recusa por sha SEM retry, analítica sobre o traço inteiro: a escrita i lê em t e grava em t+L; recusa se outra
    # escrita no MESMO grafo grava dentro de (t, t+L]. Eventos do mesmo card a menos de 3 s viram um só (o Linear
    # registra criação e atividade da mesma chamada separadas).
    t = json.load(open(f"{S}/trace.json"))
    d, last = [], {}
    for e in t:
        if e[1] in last and e[0] - last[e[1]] < 3:
            last[e[1]] = e[0]
            continue
        last[e[1]] = e[0]
        d.append(e)

    def rate(L, key, other):
        m = 0
        for i, e in enumerate(d):
            m += any(j != i and e[0] < f[0] + L <= e[0] + L and key(f) == key(e) and other(e, f) for j, f in enumerate(d))
        return round(m / len(d), 4)
    for L in [float(x) for x in sys.argv[4:]] or [2.0, 5.0]:
        print(json.dumps({"L_s": L, "writes": len(d),
                          "repo_graph": rate(L, lambda e: e[2], lambda e, f: e[1] != f[1]),
                          "card_graph": rate(L, lambda e: e[1], lambda e, f: True)}))
