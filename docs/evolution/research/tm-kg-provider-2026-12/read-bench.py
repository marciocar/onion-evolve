"""Leituras pedidas pela kg-ssot (SAC-853): popula um armazém kg com N cards e mede.

uso: python3 -I -B readbench.py <worktree> <root_absoluto> <N>
Cria KG-1 pelo tm.sh (o caminho real) e replica o grafo dele para KG-2..KG-N por write_many em lotes
(o mesmo armazém, o mesmo julgamento), com estados e projetos variados.
"""
import json, os, subprocess, sys, time
WT, ROOT, N = sys.argv[1], sys.argv[2], int(sys.argv[3])
sys.path.insert(0, os.path.join(WT, "vendor/kg-ssot/tools"))
import kg_store  # noqa: E402

env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "KG_TASKS"))}
env.update({"TASK_MANAGER_PROVIDER": "kg", "KG_TASKS_ROOT": ROOT, "TM_ENV_FILE": os.path.join(ROOT + "-x", "none")})
tm = ["bash", os.path.join(WT, ".claude/utils/task-manager/tm.sh")]
r = subprocess.run(tm + ["item.create", "--title", "Card modelo", "--description", "descrição " * 40,
                         "--project", "Core"], env=env, capture_output=True, text=True)
assert r.returncode == 0, r.stderr
st = kg_store.VersionedStore(ROOT, init=True)
tpl = st.read("cards/kg-1.kg.yaml")
states = ["Backlog", "Todo", "In Progress", "Done", "Canceled"]
batch, t0 = [], time.time()
for n in range(2, N + 1):
    s = states[n % 5]
    txt = tpl.replace("KG_1", f"KG_{n}").replace("KG-1", f"KG-{n}").replace("kg-1", f"kg-{n}")
    txt = txt.replace("state: Backlog", f"state: {s}").replace("Card modelo", f"Card {n}")
    txt = txt.replace("project: Core", f"project: P{n % 7}")
    batch.append((f"cards/kg-{n}.kg.yaml", txt))
    if len(batch) == 100 or n == N:
        res = st.write_many(batch, message=f"readbench {n}")
        assert res["written"], json.dumps(res)[:400]
        batch = []
print(json.dumps({"cards": len([x for x in st.list() if x.startswith("cards/")]), "populate_s": round(time.time() - t0, 1)}))


def timed(args):
    t = time.time()
    r = subprocess.run(tm + args, env=env, capture_output=True, text=True)
    return round(time.time() - t, 2), r.returncode, r.stdout


for label, args in (("item.list(pulso: --state-type backlog,unstarted,started)", ["item.list", "--state-type", "backlog,unstarted,started"]),
                    ("item.list(tudo)", ["item.list", "--limit", "1000"]),
                    ("item.create", ["item.create", "--title", "novo"]),
                    ("comment.add", ["comment.add", "KG-2", "oi"]),
                    ("status.transition", ["status.transition", "KG-3", "Done"])):
    s1, rc, out = timed(args)
    s2, _, _ = timed(args) if label.startswith("item.list") else (None, None, None)
    cnt = json.loads(out).get("count") if out.strip().startswith("{") else None
    print(json.dumps({"op": label, "s": s1, "s2": s2, "rc": rc, "count": cnt}))
