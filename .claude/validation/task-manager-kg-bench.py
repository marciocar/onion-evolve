#!/usr/bin/env python3
"""Bancada do provider `kg` do task manager (SAC-853): a catraca COMPORTAMENTAL, par da REGRA 104.

Roda pela família run_task_manager_kg_selftests do lint-selftest.sh. Local e sem rede: cada caso cria um armazém
num diretório temporário (KG_TASKS_ROOT, fora de worktree git) e chama o `tm.sh` de verdade com
TASK_MANAGER_PROVIDER=kg. A verificação lê o armazém POR FORA do adapter (kg_store e kg_validate vendorizados), para
que um adapter que diga ok sem gravar não passe.

Por que existe: a REGRA 104 (Executável do adapter e declaração de capacidades listam os mesmos verbos) confere a
LISTA, não o comportamento. O spike SAC-837 mediu um mutante que respondia ok sem gravar com a REGRA 104 verde. A
decisão D_ONION_TRACKER_SOURCE_WINDOW_SPLIT_1205 pede a catraca dupla: esta bancada (o card criado pelo tm.sh existe
no grafo, passa no contrato e no gate, e a ida e volta não perde campo) mais a REGRA 104.

Três partes, no molde das bancadas do Linear e do ClickUp:
  1. CASOS: pelo tm.sh, um por comportamento;
  2. CÓPIA LIMPA: a árvore copiada roda os casos-alvo dos mutantes e TEM de ficar verde antes de qualquer mutante contar;
  3. MUTANTES: cada um reverte UMA cura na cópia e EXIGE que o caso dela reprove.
Saída: `ok   …` por caso verde, `FALHA (n):` no fim com `- …` por vermelho; última linha com as contagens; rc 0 ou 1.
"""
import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = (sys.argv[1] if len(sys.argv) > 1 else
        subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or os.getcwd())
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
VENDOR = os.path.join(ROOT, "vendor", "kg-ssot", "tools")
sys.path.insert(0, VENDOR)
import kg_store  # noqa: E402
import kg_validate  # noqa: E402
import yaml  # noqa: E402

SCRATCH = tempfile.mkdtemp(prefix="tm-kg-bench-")


def new_root():
    return os.path.join(tempfile.mkdtemp(dir=SCRATCH), "store")


def run(tm_dir, root, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS"))}
    env.update({"TASK_MANAGER_PROVIDER": "kg", "TM_ENV_FILE": os.path.join(SCRATCH, "nao-existe.env"), "LC_ALL": "C.UTF-8"})
    if root is not None:
        env["KG_TASKS_ROOT"] = root
    try:
        p = subprocess.run(["bash", os.path.join(tm_dir, "tm.sh"), *args], capture_output=True, text=True, env=env,
                           timeout=60, cwd=SCRATCH)
    except subprocess.TimeoutExpired:
        return 124, None, "timeout: o verbo não terminou em 60 s"
    try:
        out = json.loads(p.stdout) if p.stdout.strip() else None
    except ValueError:
        out = None
    return p.returncode, out, p.stderr.strip()


def graph(root, key):
    """O grafo do card lido POR FORA do adapter: (doc, nó) ou (None, motivo)."""
    try:
        st = kg_store.VersionedStore(root)
        doc = yaml.safe_load(st.read(f"cards/{key.lower()}.kg.yaml"))
    except (kg_store.StoreError, OSError) as exc:
        return None, f"o grafo de {key} não existe no armazém ({type(exc).__name__})"
    node = next((n for n in doc.get("nodes", []) if n.get("id") == key.replace("-", "_")), None)
    return (doc, node) if node else (None, f"o grafo de {key} não tem o nó do card")


def must_ok(root):
    """O contrato MUST (kg_validate) sobre todos os grafos do armazém: None se todos passam."""
    files = sorted(glob.glob(os.path.join(root, "cards", "*.kg.yaml")))
    if not files:
        return "nenhum grafo de card no armazém"
    p = subprocess.run([sys.executable, "-I", "-B", os.path.join(VENDOR, "kg_validate.py"), *files],
                       capture_output=True, text=True, timeout=120)
    return None if p.returncode == 0 else f"kg_validate rc {p.returncode}: {(p.stdout + p.stderr).strip()[:200]}"


def gate_ok(root):
    """O kg_gate do adotante sobre os grafos do armazém num repo git descartável: nenhum na dívida herdada."""
    g = tempfile.mkdtemp(dir=SCRATCH)
    shutil.copytree(os.path.join(root, "cards"), os.path.join(g, "cards"))
    git = ["git", "-C", g, "-c", "user.email=bench@local", "-c", "user.name=bench"]
    for a in (["init", "-q"], ["add", "."], ["commit", "-qm", "cards"]):
        subprocess.run(git + a, capture_output=True, check=True)
    gate = [sys.executable, "-I", "-B", os.path.join(VENDOR, "kg_gate.py"), "--repo", g]
    u = subprocess.run(gate + ["--update"], capture_output=True, text=True, timeout=120)
    p = subprocess.run(gate, capture_output=True, text=True, timeout=120)
    if u.returncode != 0 or p.returncode != 0 or ", 0 in the inherited debt" not in u.stdout + u.stderr:
        return f"kg_gate update rc {u.returncode}, gate rc {p.returncode}: {(u.stdout + p.stdout + p.stderr).strip()[-200:]}"
    return None


# ── casos ──────────────────────────────────────────────────────────────────────────────────────────
def c_create(tm):
    root = new_root()
    rc, out, err = run(tm, root, "item.create", "--title", "Card da catraca", "--description", "corpo", "--project", "Core")
    if rc != 0 or not out or out.get("identifier") != "KG-1":
        return f"item.create rc {rc}: {err[:150]}"
    doc, node = graph(root, "KG-1")
    if doc is None:
        return node
    if node.get("label") != "Card da catraca" or node["x_task"].get("state") != "Backlog":
        return f"o nó lido do grafo não bate: label {node.get('label')!r}, estado {node['x_task'].get('state')!r}"
    return must_ok(root) or gate_ok(root)


def c_roundtrip(tm):
    root = new_root()
    sent = {"title": "Ida e volta ç", "description": "descrição\ncom duas linhas", "project": "Core", "priority": 2}
    rc, out, err = run(tm, root, "item.create", "--title", sent["title"], "--description", sent["description"],
                       "--project", sent["project"], "--priority", str(sent["priority"]), "--state", "Todo")
    if rc != 0:
        return f"item.create rc {rc}: {err[:150]}"
    body = "comentário com acento e `crase`\nsegunda linha"
    rc, _, err = run(tm, root, "comment.add", "KG-1", body)
    if rc != 0:
        return f"comment.add rc {rc}: {err[:150]}"
    rc, out, err = run(tm, root, "item.read", "KG-1")
    if rc != 0 or not out:
        return f"item.read rc {rc}: {err[:150]}"
    got = {"title": out.get("title"), "description": out.get("description"),
           "project": (out.get("project") or {}).get("name"), "priority": out.get("priority")}
    if got != sent:
        return f"item.read perdeu campo: enviado {sent}, lido {got}"
    if out["state"] != {"name": "Todo", "type": "unstarted"}:
        return f"estado lido {out['state']}"
    if [c["body"] for c in out.get("comments", [])] != [body]:
        return f"comentário lido {[c['body'] for c in out.get('comments', [])]!r}"
    rc, lst, err = run(tm, root, "item.list", "--with-description")
    row = next((i for i in (lst or {}).get("issues", []) if i["identifier"] == "KG-1"), None)
    if rc != 0 or not row or row.get("description") != sent["description"] or row.get("title") != sent["title"]:
        return f"item.list rc {rc} não devolve o card com os mesmos campos: {str(row)[:150]}"
    doc, node = graph(root, "KG-1")
    if doc is None or node.get("narrative") != sent["description"] or node["x_task"]["comments"][0]["body"] != body:
        return "o grafo, lido por fora do adapter, não guarda a descrição ou o comentário enviados"
    return must_ok(root)


def c_transition(tm):
    root = new_root()
    run(tm, root, "item.create", "--title", "T")
    rc, out, err = run(tm, root, "status.transition", "KG-1", "Done", "--by", "bench")
    if rc != 0 or not out or out.get("to") != "Done":
        return f"status.transition rc {rc}: {err[:150]}"
    doc, node = graph(root, "KG-1")
    if doc is None:
        return node
    hist = [(h.get("from"), h.get("to")) for h in node["x_task"]["history"]]
    if node.get("status") != "done" or node["x_task"]["state"] != "Done" or hist != [(None, "Backlog"), ("Backlog", "Done")]:
        return f"grafo: status {node.get('status')!r}, estado {node['x_task']['state']!r}, histórico {hist}"
    rc, _, _ = run(tm, root, "status.transition", "KG-1", "Inexistente")
    if rc != 2:
        return f"estado desconhecido saiu rc {rc} (esperado 2)"
    return must_ok(root)


def c_conflict(tm):
    root = new_root()
    run(tm, root, "item.create", "--title", "C")
    rc, out, err = run(tm, root, "status.transition", "KG-1", "Todo", "--expected-sha256", "0" * 64)
    if rc != 1 or not out or out.get("reason") != "conflict":
        return f"sha velho não deu conflito: rc {rc}, {str(out)[:120]} {err[:80]}"
    doc, node = graph(root, "KG-1")
    if doc is None or node["x_task"]["state"] != "Backlog":
        return "o conflito gravou mesmo assim"
    return None


def c_list_filter(tm):
    root = new_root()
    for t in ("A", "B", "C"):
        run(tm, root, "item.create", "--title", t)
    run(tm, root, "status.transition", "KG-2", "In Progress")
    run(tm, root, "status.transition", "KG-3", "Done")
    rc, out, err = run(tm, root, "item.list", "--state-type", "backlog,started")
    got = [i["identifier"] for i in (out or {}).get("issues", [])]
    if rc != 0 or got != ["KG-2", "KG-1"]:
        return f"item.list --state-type backlog,started devolveu {got} (rc {rc}), esperado KG-2, KG-1"
    rc, out, _ = run(tm, root, "item.list", "--limit", "1")
    if rc != 0 or not out or out.get("count") != 1 or not out.get("truncated"):
        return f"item.list --limit 1 não marcou truncated: {str(out)[:150]}"
    return None


def c_parent(tm):
    root = new_root()
    run(tm, root, "item.create", "--title", "Mãe")
    rc, _, _ = run(tm, root, "hierarchy.subtask_create", "KG-9", "--title", "órfã")
    if rc != 1:
        return f"subtarefa de mãe inexistente saiu rc {rc} (esperado 1)"
    rc, out, err = run(tm, root, "hierarchy.subtask_create", "KG-1", "--title", "Filha")
    if rc != 0:
        return f"subtask_create rc {rc}: {err[:120]}"
    rc, subs, _ = run(tm, root, "hierarchy.subtask_list", "KG-1")
    if rc != 0 or [s["identifier"] for s in subs or []] != ["KG-2"]:
        return f"subtask_list devolveu {subs}"
    return must_ok(root)


def c_root(tm):
    rc, _, err = run(tm, None, "item.list")
    if rc != 2 or "KG_TASKS_ROOT" not in err:
        return f"sem KG_TASKS_ROOT saiu rc {rc} ({err[:80]}), esperado 2"
    rc, _, _ = run(tm, "relativo/store", "item.list")
    if rc != 2:
        return f"KG_TASKS_ROOT relativo saiu rc {rc}, esperado 2"
    return None


def c_parity(tm):
    """REGRA 104 sobre a árvore (a cópia tem o layout do repo): executável e declaração com os mesmos verbos."""
    base = os.path.dirname(os.path.dirname(os.path.dirname(tm)))
    p = subprocess.run(["bash", os.path.join(ROOT, ".claude", "validation", "task-manager-executable-check.sh"), base,
                        "--format", "tsv"], capture_output=True, text=True, timeout=120)
    bad = [line for line in p.stdout.splitlines() if "/kg." in line]
    return None if not bad else f"REGRA 104 vermelha para o kg: {bad[0][:160]}"


CASES = [
    ("create", "item.create grava o card no grafo, lido por fora do adapter, e o armazém passa no contrato e no gate", c_create),
    ("roundtrip", "ida e volta sem perda: create + comment.add voltam iguais no item.read, no item.list e no grafo", c_roundtrip),
    ("transition", "status.transition grava estado, status do contrato e histórico; estado desconhecido sai rc 2", c_transition),
    ("conflict", "sha velho no --expected-sha256 dá conflito rc 1 e nada é gravado", c_conflict),
    ("list", "item.list filtra por state.type, ordena do mais novo e marca truncated no --limit", c_list_filter),
    ("parent", "subtarefa exige mãe existente e aparece no subtask_list", c_parent),
    ("root", "sem KG_TASKS_ROOT, ou com caminho relativo, sai rc 2 sem tocar disco", c_root),
    ("parity", "REGRA 104 verde para o kg (executável e declaração listam os mesmos verbos)", c_parity),
]

# (âncora no kg.py, substituição, caso que TEM de reprovar)
MUTANTS = [
    ('        res = st.write(name_of(key), dump(doc), message=f"tm item.create {key}", expected_sha256=kg_store.NEW)\n',
     '        res = {"written": True, "sha256": "0" * 64, "ref": 0, "reason": None}\n', "create"),
    ('            node["narrative"] = o["description"]\n        xt = {', '            pass\n        xt = {', "roundtrip"),
    ('        cs.append({"at": ts, "body": body,', '        [].append({"at": ts, "body": body,', "roundtrip"),
    ('        node["status"] = STATES[state][1]\n', '        pass\n', "transition"),
    ('            res = write(st, key, doc, message, expected or sha)', '            res = write(st, key, doc, message, None)', "conflict"),
    ('        if types and v["state"]["type"] not in types:', '        if False:', "list"),
    ('        load(st, parent)  # a mãe precisa existir', '        pass', "parent"),
    ('    if not os.path.isabs(root):', '    if False:', "root"),
    ('        print("\\n".join(CAPABILITIES))', '        print("\\n".join(CAPABILITIES + ["item.archive"]))', "parity"),
    ('               "edges": [{"from": nid, "to": f"{nid}_BOARD", "edge_type": "TRACES_TO"}]}',
     '               "edges": []}', "create"),
]


def copy_tree(dst):
    """A árvore mínima com o layout do repo: o kg.py acha o vendor por parents[3] e a REGRA 104 lê adapters/."""
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    for n in ("kg.py", "kg.capabilities.tsv"):
        shutil.copy2(os.path.join(TM_DIR, "adapters", n), os.path.join(tm, "adapters", n))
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
        target_cases = sorted({m[2] for m in MUTANTS})
        clean_bad = [f"({c}) {w}" for c in target_cases if (w := by_id[c][2](cp))]
        if clean_bad:
            fails.append("cópia limpa NÃO ficou verde no arranjo dos mutantes — nenhum mutante conta: " + "; ".join(clean_bad))
        else:
            print(f"ok   cópia limpa verde nos {len(target_cases)} casos-alvo dos mutantes")
        target = os.path.join(cp, "adapters", "kg.py")
        src = open(target, encoding="utf-8").read()
        for old, new, want in MUTANTS:
            if src.count(old) != 1:
                fails.append(f"mutante não aplicou (âncora {src.count(old)}×): {old.strip()[:60]!r} → ({want})")
                continue
            with open(target, "w", encoding="utf-8") as fh:
                fh.write(src.replace(old, new))
            why = by_id[want][2](cp)
            if why and not clean_bad:
                killed += 1
                note = ""
                if want == "create" and "write" in old and not c_parity(cp):
                    note = " — e a REGRA 104 segue VERDE nele: a paridade não vê o card que não nasce"
                print(f"ok   mutante morde → ({want}) reprova [{' '.join(old.split())[:50]}]: {' '.join(why.split())[:90]}{note}")
            elif not clean_bad:
                fails.append(f"mutante NÃO morde: ({want}) segue verde com a cura revertida: {' '.join(old.split())[:70]}")
        with open(target, "w", encoding="utf-8") as fh:
            fh.write(src)
    finally:
        shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print("\nFALHA (%d):\n- %s" % (len(fails), "\n- ".join(fails)))
    print(f"\ntask-manager-kg-bench: {oks}/{len(CASES)} caso(s) verdes; {killed}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'VERMELHA' if clean_bad else 'verde'}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
