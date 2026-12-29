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
As três rodam em faixas paralelas (KG-vps-740 mediu 300 s em série, metade do teto da família): cada faixa é um processo
com pasta temporária própria, e cada lote de mutantes tem a SUA cópia, provada limpa antes. TM_KG_BENCH_LANES muda o
número de faixas (padrão: até 4, nunca mais que os núcleos dados); 1 é a ordem em série.
Saída: `ok   …` por caso verde, `FALHA (n):` no fim com `- …` por vermelho; última linha com as contagens; rc 0 ou 1.
"""
import concurrent.futures
import ctypes
import glob
import json
import multiprocessing
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = (sys.argv[1] if len(sys.argv) > 1 else
        subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or os.getcwd())
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
VENDOR = os.path.join(ROOT, "vendor", "kg-ssot", "tools")
sys.path.insert(0, VENDOR)
import kg_store  # noqa: E402
import kg_validate  # noqa: E402
import yaml  # noqa: E402

SCRATCH = tempfile.mkdtemp(prefix="tm-kg-bench-")


# Buscar antes de abrir card (SAC-1233): o tm.sh recusa o item.create sem --related ou --no-match. Esta bancada mede o
# adapter, não o portão (a bancada dele é a task-manager-create-search-bench.py): declara a relação com um id fixo e
# confere a linha que o portão grava no corpo.
GATE_FOOTER = "Relacionados (busca antes de abrir): BENCH-0\n\nOrigem: pedido"


def gated(args):
    args = list(args)
    if args[:1] == ["item.create"] and "--related" not in args and "--no-match" not in args:
        args += ["--related", "BENCH-0"]
    if args[:1] == ["item.create"] and "--origin" not in args:
        args += ["--origin", "pedido"]   # a origem é obrigatória (SAC-1295); esta bancada mede outra coisa e declara «pedido»
    return args


def with_gate(desc):
    return (desc + "\n\n" + GATE_FOOTER) if desc else GATE_FOOTER


def new_root():
    return os.path.join(tempfile.mkdtemp(dir=SCRATCH), "store")


def spawn(tm_dir, root, *args, hold=None):
    """O mesmo que run(), em segundo plano: devolve o Popen (a concorrência de verdade, processos separados)."""
    return subprocess.Popen(["bash", os.path.join(tm_dir, "tm.sh"), *gated(args)], stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, text=True, errors="replace", env=_env(root, hold), cwd=SCRATCH)


def reap(p):
    try:
        out, err = p.communicate(timeout=60)
    except subprocess.TimeoutExpired:
        p.kill()
        return 124, None, "timeout"
    try:
        return p.returncode, json.loads(out) if out.strip() else None, err.strip()
    except ValueError:
        return p.returncode, None, err.strip()


def _env(root, hold=None):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS"))}
    env.update({"TM_CARD_NODES_ROOT": os.path.join(SCRATCH, "card-nodes"), "TASK_MANAGER_PROVIDER": "kg", "TM_ENV_FILE": os.path.join(SCRATCH, "nao-existe.env"), "LC_ALL": "C.UTF-8", "XDG_STATE_HOME": os.path.join(SCRATCH, "state")})
    if root is not None:
        env["KG_TASKS_ROOT"] = root
    if hold is not None:
        env["KG_TASKS_HOLD_S"] = str(hold)
    return env


def run(tm_dir, root, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS"))}
    env.update({"TM_CARD_NODES_ROOT": os.path.join(SCRATCH, "card-nodes"), "TASK_MANAGER_PROVIDER": "kg", "TM_ENV_FILE": os.path.join(SCRATCH, "nao-existe.env"), "LC_ALL": "C.UTF-8", "XDG_STATE_HOME": os.path.join(SCRATCH, "state")})
    if root is not None:
        env["KG_TASKS_ROOT"] = root
    try:
        p = subprocess.run(["bash", os.path.join(tm_dir, "tm.sh"), *gated(args)], capture_output=True, text=True, errors="replace", env=env,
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
    if u.returncode != 0 or p.returncode != 0:
        return f"kg_gate update rc {u.returncode}, gate rc {p.returncode}: {(u.stdout + p.stdout + p.stderr).strip()[-200:]}"
    # A dívida herdada se lê da BASE gravada (um registro por grafo, campo `must`), nunca da prosa do kg_gate:
    # a frase muda com a língua (KG_SSOT_LANG/LANG) e com a versão. Registro com `must` não vazio = grafo na dívida.
    recs = sorted(glob.glob(os.path.join(g, ".kg-ssot", "gate", "graphs", "*.json")))
    if not recs:
        return "kg_gate --update não gravou registro de grafo em .kg-ssot/gate/graphs"
    held = []
    for r in recs:
        try:
            with open(r, encoding="utf-8") as fh:
                rec = json.load(fh)
        except (OSError, ValueError) as e:
            return f"kg_gate: registro da base ilegível {os.path.basename(r)}: {e}"
        if not isinstance(rec, dict) or rec.get("must"):
            held.append(r)
    if held:
        return f"kg_gate: {len(held)} grafo(s) na dívida herdada: {', '.join(os.path.basename(r) for r in held)[:200]}"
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
    sent = {**sent, "description": with_gate(sent["description"])}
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


def c_numtext(tm):
    """Texto com forma de número do YAML 1.2 (KG-3): título/rótulo, comentário, autor, projeto e descrição voltam texto no
    leitor do contrato; id, datas e prioridade seguem como eram. O adapter relê pelo 1.1 e não vê a troca: quem julga é o
    kg_validate."""
    for v in ("1234567890e12345", "0123456789012389", "1234567890123456", "12e3", "0o17", "0x1F"):
        root = new_root()
        rc, _, err = run(tm, root, "item.create", "--title", v, "--project", v, "--priority", "2")
        if rc != 0:
            return f"item.create com título {v} saiu rc {rc}: {err[-120:]}"
        for a in (["comment.add", "KG-1", v, "--by", v], ["item.update", "KG-1", "--title", v, "--description", v]):
            rc, _, err = run(tm, root, *a)
            if rc != 0:
                return f"{a[0]} com {v} saiu rc {rc}: {err[-120:]}"
        text = kg_store.VersionedStore(root).read("cards/kg-1.kg.yaml")
        node = next(n for n in kg_validate.parse_v1(text)[0]["nodes"] if n["id"] == "KG_1")
        xt = node["x_task"]
        got = [node["label"], node["narrative"], xt["project"], xt["comments"][0]["body"], xt["comments"][0]["by"]]
        if got != [v] * 5:
            return f"{v} lido pelo contrato como {got!r}"
        if "- id: KG_1\n" not in text or f"created_at: '{xt['created_at']}'" not in text or xt["priority"] != 2:
            return f"id, data ou prioridade mudou de forma com {v}"
        rc, out, err = run(tm, root, "item.read", "KG-1")
        if rc != 0 or out["title"] != v or out["comments"][0]["body"] != v or out["project"]["name"] != v:
            return f"item.read com {v}: rc {rc} {err[:100]}"
        why = must_ok(root)
        if why:
            return why
    return None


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
    rc, out, _ = run(tm, root, "status.transition", "KG-1", "done")
    doc, node = graph(root, "KG-1")
    if rc != 0 or not (out or {}).get("unchanged") or len(node["x_task"]["history"]) != 2:
        return f"transição para o mesmo estado gravou histórico falso (rc {rc}, {len(node['x_task']['history'])} entradas)"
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
    if rc != 0 or [s["identifier"] for s in (subs or {}).get("subtasks", [])] != ["KG-2"]:
        return f"subtask_list devolveu {subs}"
    # a mãe diz o título e o estado da filha, antes e depois da transição: é daí que o condutor do ciclo mede a etapa work
    for name, kind in (("Backlog", "backlog"), ("Done", "completed")):
        if name == "Done" and run(tm, root, "status.transition", "KG-2", "Done")[0] != 0:
            return "status.transition KG-2 Done falhou"
        rc, out, _ = run(tm, root, "item.read", "KG-1")
        want = [{"identifier": "KG-2", "title": "Filha", "state": {"name": name, "type": kind}, "estimate": None}]
        if rc != 0 or (out or {}).get("hierarchy", {}).get("subtasks") != want:
            return f"item.read KG-1 não traz a subtarefa com título e estado {name}: {str((out or {}).get('hierarchy'))[:160]}"
    bad = must_ok(root)
    if bad:
        return bad
    # uma filha sem `state:` no disco entra com state nulo, e a leitura da mãe segue rc 0 (KG-6, achado do revisor)
    root, why = stateless_child(tm)
    if why:
        return why
    rc, out, err = run(tm, root, "item.read", "KG-1")
    want = [{"identifier": "KG-2", "title": "Sem estado", "state": None, "estimate": None}]
    if rc != 0 or (out or {}).get("hierarchy", {}).get("subtasks") != want or "Traceback" in err:
        return f"filha sem state derrubou o item.read da mãe: rc {rc} {str((out or {}).get('hierarchy'))[:120]} ({err[:80]})"
    return None


def c_points(tm):
    """SAC-1592: os pontos gravados voltam em toda leitura, e o inválido sai rc 2 sem tocar o card."""
    root = new_root()
    run(tm, root, "item.create", "--title", "Mãe")
    run(tm, root, "hierarchy.subtask_create", "KG-1", "--title", "Filha")
    rc, out, err = run(tm, root, "estimate.points", "KG-2", "5")
    if rc != 0 or not out or (out.get("issue"), out.get("estimate"), out.get("previous")) != ("KG-2", 5, None):
        return f"estimate.points rc {rc}: {str(out)[:120]} {err[:120]}"
    doc, node = graph(root, "KG-2")
    if doc is None or node["x_task"].get("estimate") != 5:
        return "o grafo, lido por fora do adapter, não guarda os pontos"
    reads = {"estimate.points_read": run(tm, root, "estimate.points_read", "KG-2")[1],
             "item.read": run(tm, root, "item.read", "KG-2")[1],
             "item.read da mãe": ((run(tm, root, "item.read", "KG-1")[1] or {}).get("hierarchy", {}).get("subtasks") or [None])[0],
             "hierarchy.subtask_list": ((run(tm, root, "hierarchy.subtask_list", "KG-1")[1] or {}).get("subtasks") or [None])[0]}
    for name, got in reads.items():
        if (got or {}).get("estimate") != 5:
            return f"{name} não devolve os 5 pontos: {str(got)[:140]}"
    before = kg_store.VersionedStore(root).read("cards/kg-2.kg.yaml")
    for bad in ("-3", "tres", "", " ", "1.5", "1000000", "5\n"):
        rc, _, err = run(tm, root, "estimate.points", "KG-2", bad)
        if rc != 2 or "Traceback" in err:
            return f"pontos inválidos {bad!r} saíram rc {rc} (esperado 2): {err[:100]}"
    for args in (["KG-2"], ["KG-2", "5", "8"], ["KG-2", "5", "--clear"]):
        if run(tm, root, "estimate.points", *args)[0] != 2:
            return f"uso errado {args} não saiu rc 2"
    if kg_store.VersionedStore(root).read("cards/kg-2.kg.yaml") != before:
        return "valor inválido gravou no card"
    rc, out, _ = run(tm, root, "estimate.points", "KG-2", "8", "--expected-sha256", "0" * 64)
    if rc != 1 or (out or {}).get("reason") != "conflict" or kg_store.VersionedStore(root).read("cards/kg-2.kg.yaml") != before:
        return f"sha velho não deu conflito, ou gravou: rc {rc} {str(out)[:120]}"
    rc, out, _ = run(tm, root, "estimate.points", "KG-2", "0")
    if rc != 0 or out.get("estimate") != 0 or out.get("previous") != 5:
        return f"0 ponto é valor, não ausência: rc {rc} {str(out)[:120]}"
    bad = must_ok(root)
    if bad:
        return bad
    rc, out, _ = run(tm, root, "estimate.points", "KG-2", "--clear")
    doc, node = graph(root, "KG-2")
    if rc != 0 or out.get("estimate") is not None or doc is None or "estimate" in node["x_task"]:
        return f"--clear não removeu os pontos: rc {rc} {str(out)[:120]}"
    return must_ok(root)


def c_priority(tm):
    """SAC-1723: a prioridade muda no card já criado e volta em toda leitura; a inválida sai rc 2 sem tocar o card."""
    root = new_root()
    run(tm, root, "item.create", "--title", "Card", "--priority", "2")
    run(tm, root, "comment.add", "KG-1", "fica aqui")
    kept = graph(root, "KG-1")[1]["x_task"]
    for raw, want in (("medium", 3), ("0", 0), ("3", 3), ("low", 4), ("HIGH", 2), ("none", 0), ("urgent", 1)):
        rc, out, err = run(tm, root, "priority.set", "KG-1", raw)
        if rc != 0 or (out or {}).get("priority") != want:
            return f"priority.set {raw} rc {rc}: {str(out)[:120]} {err[:120]}"
        doc, node = graph(root, "KG-1")
        if doc is None or node["x_task"].get("priority") != want:
            return f"o grafo, lido por fora do adapter, não guarda a prioridade {want}"
    own = ("priority", "updated_at")   # tudo o mais no card fica como estava
    if len(kept["comments"]) != 1 or {k: v for k, v in node["x_task"].items() if k not in own} != {k: v for k, v in kept.items() if k not in own}:
        return "priority.set mexeu nos comentários ou em outro campo do card"
    if (run(tm, root, "item.read", "KG-1")[1] or {}).get("priority") != 1 or [i.get("priority") for i in (run(tm, root, "item.list")[1] or {}).get("issues", [])] != [1]:
        return "o item.read ou o item.list não devolve a prioridade nova"
    before = kg_store.VersionedStore(root).read("cards/kg-1.kg.yaml")
    for args in (["KG-1", "5"], ["KG-1", "-1"], ["KG-1", "alta"], ["KG-1", ""], ["KG-1", "2\n"], ["KG-1", "\u0662"], ["KG-1"], ["KG-1", "1", "2"]):
        rc, _, err = run(tm, root, "priority.set", *args)
        if rc != 2 or "Traceback" in err:
            return f"uso inválido {args} saiu rc {rc} (esperado 2): {err[:100]}"
    rc, out, _ = run(tm, root, "priority.set", "KG-1", "1")
    if rc != 0 or (out or {}).get("unchanged") is not True:
        return f"a mesma prioridade não saiu unchanged: rc {rc} {str(out)[:120]}"
    rc, out, _ = run(tm, root, "priority.set", "KG-1", "4", "--expected-sha256", "0" * 64)
    if rc != 1 or (out or {}).get("reason") != "conflict":
        return f"sha velho não deu conflito: rc {rc} {str(out)[:120]}"
    if kg_store.VersionedStore(root).read("cards/kg-1.kg.yaml") != before:
        return "uso inválido, repetição ou conflito gravou no card"
    return must_ok(root)


def c_recipe(tm):
    """A receita do progress-derivation.md, extraída do texto e rodada como está: pondera, e card inexistente falha.
    Controle: sem a linha do pipefail, a mesma receita diz «nenhuma subtask» com rc 0 (o defeito de 2026-12-25)."""
    if not shutil.which("jq"):
        return SKIP
    with open(os.path.join(TM_DIR, "progress-derivation.md"), encoding="utf-8") as fh:
        blocks = [b.split("```", 1)[0] for b in fh.read().split("```bash\n")[1:]]
    recipe = next((b for b in blocks if "hierarchy.subtask_list <ID>" in b), None)
    if recipe is None or "set -o pipefail\n" not in recipe:
        return "a receita sumiu do progress-derivation.md, ou perdeu o pipefail"
    root = new_root()
    run(tm, root, "item.create", "--title", "Mãe")
    for title, points in (("Filha um", "5"), ("Filha dois", "3")):
        _, kid, _ = run(tm, root, "hierarchy.subtask_create", "KG-1", "--title", title)
        run(tm, root, "estimate.points", kid["identifier"], points)
    run(tm, root, "status.transition", "KG-2", "Done")

    def go(text, ident):
        p = subprocess.run(["bash", "-c", text.replace("<ID>", ident)], capture_output=True, text=True, timeout=60, cwd=ROOT,
                           env={**_env(root), "TMPDIR": SCRATCH})
        return p.returncode, p.stdout
    rc, out = go(recipe, "KG-1")
    if rc != 0 or not out.startswith("percent=62\tmethod=story_points\t"):
        return f"a receita não ponderou: rc {rc} {out[:120]}"
    rc, out = go(recipe, "KG-99")
    if rc == 0 or "percent=" in out:
        return f"card inexistente virou progresso: rc {rc} {out[:120]}"
    rc, out = go(recipe.replace("set -o pipefail\n", ""), "KG-99")
    return None if rc == 0 and "method=none" in out else f"o controle sem pipefail não reproduz o defeito: rc {rc} {out[:120]}"


def stateless_child(tm):
    """Armazém com a mãe KG-1 e a filha KG-2 cujo `state:` foi tirado à mão do disco: (root, None) ou (None, motivo)."""
    root = new_root()
    run(tm, root, "item.create", "--title", "Mãe")
    run(tm, root, "hierarchy.subtask_create", "KG-1", "--title", "Sem estado")
    f = os.path.join(root, "cards", "kg-2.kg.yaml")
    txt = open(f, encoding="utf-8").read()
    cut = "\n".join(ln for ln in txt.split("\n") if not ln.strip().startswith("state:"))
    if cut == txt:
        return None, "a bancada não achou a linha state: da filha para tirar"
    open(f, "w", encoding="utf-8").write(cut)
    return root, None


def c_stateless_read(tm):
    root, why = stateless_child(tm)
    if why:
        return why
    rc, out, err = run(tm, root, "item.read", "KG-2")
    if rc != 0 or (out or {}).get("identifier") != "KG-2" or "state" not in (out or {}) or out["state"] is not None \
            or "Traceback" in err:
        return f"card sem state no item.read dele: rc {rc} state={str((out or {}).get('state'))[:60]} ({err[:80]})"
    return None


def c_stateless_list(tm):
    root, why = stateless_child(tm)
    if why:
        return why
    rc, out, err = run(tm, root, "item.list")
    got = {i["identifier"]: i["state"] for i in (out or {}).get("issues", [])}
    if rc != 0 or got != {"KG-1": {"name": "Backlog", "type": "backlog"}, "KG-2": None} or "Traceback" in err:
        return f"card sem state derrubou o item.list: rc {rc} {str(got)[:120]} ({err[:80]})"
    for flt in (("--state", "Backlog"), ("--state-type", "backlog")):
        rc, out, err = run(tm, root, "item.list", *flt)
        ids = [i["identifier"] for i in (out or {}).get("issues", [])]
        if rc != 0 or ids != ["KG-1"] or "Traceback" in err:
            return f"item.list {' '.join(flt)} com card sem state: rc {rc} {ids} ({err[:80]})"
    return None


def c_root(tm):
    rc, _, err = run(tm, None, "item.list")
    if rc != 2 or "KG_TASKS_ROOT" not in err:
        return f"sem KG_TASKS_ROOT saiu rc {rc} ({err[:80]}), esperado 2"
    rel = f"relativo-{os.urandom(4).hex()}"
    rc, _, _ = run(tm, f"{rel}/store", "item.list")
    if rc != 2:
        return f"KG_TASKS_ROOT relativo saiu rc {rc}, esperado 2"
    if os.path.exists(os.path.join(SCRATCH, rel)):
        return "KG_TASKS_ROOT relativo criou pasta antes de recusar"
    root = new_root()
    for args, why in ((["item.create", "--title", "x", "--priority", "9"], "prioridade 9"),
                      (["item.create", "--title", "--description", "d"], "--title sem valor"),
                      (["item.list", "--state-type", "bogus"], "--state-type desconhecido")):
        rc, _, _ = run(tm, root, *args)
        if rc != 2:
            return f"{why} saiu rc {rc}, esperado 2"
    # o portão do item.create também recusa a prioridade 9, antes do adaptador, e escondia a recusa DELE (o mutante ficou
    # verde na bancada completa de 2026-12-26). Por isso o adaptador é chamado direto, e diz o motivo
    p = subprocess.run(["python3", "-I", "-B", os.path.join(tm, "adapters", "kg.py"), "item.create", "--title", "x", "--priority", "9"],
                       capture_output=True, text=True, env=_env(root), timeout=60, cwd=SCRATCH)
    if p.returncode != 2 or "--priority precisa ser" not in p.stderr:
        return f"o adaptador, chamado direto, aceitou a prioridade 9: rc {p.returncode} ({p.stderr[-80:]}), esperado 2"
    return None


def c_inrepo(tm):
    """O armazém nunca entra na varredura do repo: KG_TASKS_ROOT dentro de um repo git sai rc 2 e não cria a pasta."""
    repo = tempfile.mkdtemp(dir=SCRATCH)
    subprocess.run(["git", "init", "-q", repo], check=True, capture_output=True)
    root = os.path.join(repo, "docs", "kg-tasks")
    rc, _, err = run(tm, root, "item.list")
    if rc != 2 or "git" not in err:
        return f"KG_TASKS_ROOT dentro de repo git saiu rc {rc} ({err[:80]}), esperado 2"
    if os.path.exists(os.path.join(repo, "docs")):
        return "KG_TASKS_ROOT dentro de repo git criou pasta antes de recusar: o armazém entraria na varredura do repo"
    return None


def c_strict(tm):
    """Entrada fora da forma sai rc 2 (achados do refutador isolado): id com quebra de linha, dias infinitos, mãe vazia,
    limite da busca < 1; e a transição sem mudança com sha velho dá conflito."""
    root = new_root()
    run(tm, root, "item.create", "--title", "A")
    rc, out, _ = run(tm, root, "id.validate", "KG-1\n")
    if rc != 0 or (out or {}).get("valid") is not False:
        return f"id.validate aceitou 'KG-1\\n': {out}"
    for args, why in ((["item.read", "KG-1\n"], "item.read com quebra de linha"),
                      (["item.list", "--older-than-days", "inf"], "--older-than-days inf"),
                      (["item.list", "--older-than-days", "1e9"], "--older-than-days 1e9"),
                      (["item.list", "--older-than-days", "9999999999"], "--older-than-days 9999999999 (estoura o timedelta)"),
                      (["item.create", "--title", "x", "--parent", ""], "--parent vazio"),
                      (["search.query", "A", "--limit", "0"], "search --limit 0")):
        rc, _, err = run(tm, root, *args)
        if rc != 2 or "Traceback" in err:
            return f"{why} saiu rc {rc} ({err[:80]}), esperado 2 sem traceback"
    for args, why in ((["item.create", "--title", "bad\udcff"], "título não UTF-8 (surrogate)"),
                      (["comment.add", "KG-1", "c\udcff"], "comentário não UTF-8 (surrogate)"),
                      (["item.update", "KG-1", "--title", "x", "--expected-sha256", ""], "--expected-sha256 vazio"),
                      (["item.list", "--older-than-days", "1_0"], "--older-than-days 1_0")):
        rc, _, err = run(tm, root, *args)
        if rc != 2 or "Traceback" in err:
            return f"{why} saiu rc {rc} ({err[:80]}), esperado 2 sem traceback"
    rc, out, _ = run(tm, root, "item.read", "KG-1")
    if rc != 0 or (out or {}).get("title") != "A" or (out or {}).get("comments"):
        return f"a entrada recusada tocou o KG-1: rc {rc} {str(out)[:80]}"
    rc, _, _ = run(tm, os.path.join(tempfile.mkdtemp(dir=SCRATCH), ".git", "kg"), "item.list")
    if rc != 2:
        return f"KG_TASKS_ROOT dentro de .git saiu rc {rc}, esperado 2"
    open(os.path.join(root, "cards", "kg-1.kg.yaml"), "a", encoding="utf-8").write("\n  : : [\n")
    rc, _, err = run(tm, root, "item.read", "KG-1")
    if rc != 1 or "Traceback" in err:
        return f"card corrompido no disco saiu rc {rc} ({err[:80]}), esperado 1 sem traceback"
    root = new_root()
    run(tm, root, "item.create", "--title", "A")
    run(tm, root, "item.create", "--title", "B")
    open(os.path.join(root, "cards", "kg-2.kg.yaml"), "w", encoding="utf-8").close()  # 0 byte: YAML válido, forma errada
    rc, out, err = run(tm, root, "item.list")
    if rc != 0 or [i["identifier"] for i in (out or {}).get("issues", [])] != ["KG-1"] or "Traceback" in err:
        return f"um card vazio derrubou o item.list dos outros: rc {rc} {str(out)[:60]} ({err[:80]})"
    rc, _, err = run(tm, root, "item.read", "KG-2")
    if rc != 1 or "Traceback" in err:
        return f"card vazio no item.read saiu rc {rc} ({err[:80]}), esperado 1 sem traceback"
    rc, out, _ = run(tm, root, "status.transition", "KG-1", "Backlog", "--expected-sha256", "0" * 64)
    if rc != 1 or (out or {}).get("reason") != "conflict":
        return f"transição sem mudança com sha velho saiu rc {rc} {str(out)[:80]} (esperado conflito)"
    return None


def history_defects(root):
    """O histórico do VersionedStore é verificável: cada evento de escrita do .kg-store/events.jsonl aponta para um blob
    em .kg-store/blobs/<sha256>.yaml cujo sha256 confere, os seq vão de 1 a N sem buraco e a cabeça de cada nome é a
    última versão registrada. Devolve a lista de defeitos (vazia = íntegro)."""
    import hashlib
    meta = os.path.join(root, ".kg-store")
    out, last = [], {}
    try:
        lines = [ln for ln in open(os.path.join(meta, "events.jsonl"), encoding="utf-8").read().splitlines() if ln.strip()]
        events = [json.loads(ln) for ln in lines]
    except (OSError, ValueError) as exc:
        return [f"events.jsonl ilegível: {exc}"]
    if not events:
        return ["events.jsonl vazio"]
    seqs = [e.get("seq") for e in events]
    if seqs != list(range(1, len(events) + 1)):
        out.append(f"seq não contínuos: {seqs[:12]}")
    for e in events:
        if e.get("op") == "delete":
            last[e["name"]] = None
            continue
        blob = os.path.join(meta, "blobs", f"{e.get('sha256')}.yaml")
        if not os.path.isfile(blob):
            out.append(f"seq {e.get('seq')}: blob ausente {os.path.basename(blob)}")
            continue
        got = hashlib.sha256(open(blob, "rb").read()).hexdigest()
        if got != e.get("sha256"):
            out.append(f"seq {e.get('seq')}: blob adulterado (sha {got[:12]} ≠ {str(e.get('sha256'))[:12]})")
        last[e["name"]] = e.get("sha256")
    for name, sha in last.items():
        head = os.path.join(root, name)
        if sha and (not os.path.isfile(head) or hashlib.sha256(open(head, "rb").read()).hexdigest() != sha):
            out.append(f"cabeça de {name} não é a última versão registrada")
    return out


def c_history(tm):
    """No armazém real do adapter (criado pelo tm.sh), o histórico é verificável; e o verificador reprova o blob
    apagado, o blob adulterado e o buraco no seq (os controles negativos são os mutantes do armazém)."""
    root = new_root()
    for args in (["item.create", "--title", "A"], ["item.create", "--title", "B", "--parent", "KG-1"],
                 ["comment.add", "KG-1", "um"], ["status.transition", "KG-1", "Done"], ["item.update", "KG-2", "--title", "B2"]):
        rc, _, err = run(tm, root, *args)
        if rc != 0:
            return f"{' '.join(args)} saiu rc {rc} ({err[:80]})"
    events = open(os.path.join(root, ".kg-store", "events.jsonl"), encoding="utf-8").read().splitlines()
    if len(events) != 7:      # cada item.create grava duas versões: o card, e as arestas dele (card-node.py, SAC-1244)
        return f"esperava 7 eventos (um por escrita), achei {len(events)}"
    bad = history_defects(root)
    if bad:
        return f"histórico íntegro reprovou: {bad[:3]}"
    meta = os.path.join(root, ".kg-store")
    first = json.loads(events[0])["sha256"]

    def corrupt(how):
        cp = os.path.join(tempfile.mkdtemp(dir=SCRATCH), "store")
        shutil.copytree(root, cp)
        blob = os.path.join(cp, ".kg-store", "blobs", f"{first}.yaml")
        if how == "apagado":
            os.remove(blob)
        elif how == "adulterado":
            open(blob, "a", encoding="utf-8").write("# adulterado\n")
        else:  # buraco no seq: some o evento 2
            ev = os.path.join(cp, ".kg-store", "events.jsonl")
            lines = open(ev, encoding="utf-8").read().splitlines()
            open(ev, "w", encoding="utf-8").write("\n".join(lines[:1] + lines[2:]) + "\n")
        return cp

    for how in ("apagado", "adulterado", "buraco"):
        if not history_defects(corrupt(how)):
            return f"o verificador não reprovou o armazém com blob {how}" if how != "buraco" else "o verificador não reprovou o buraco no seq"
    return must_ok(root)


def c_concurrency(tm):
    """Processos reais sobrepostos pela costura KG_TASKS_HOLD_S (pausa entre ler e gravar)."""
    root = new_root()
    a, b = spawn(tm, root, "item.create", "--title", "A", hold=1.5), spawn(tm, root, "item.create", "--title", "B", hold=1.5)
    (ra, oa, ea), (rb, ob, eb) = reap(a), reap(b)
    if ra != 0 or rb != 0:
        return f"dois item.create simultâneos: rc {ra}/{rb} ({ea[:60]} {eb[:60]}); os dois têm de entrar (retry)"
    if {oa["identifier"], ob["identifier"]} != {"KG-1", "KG-2"} or graph(root, "KG-2")[0] is None:
        return f"ids dos creates simultâneos: {oa['identifier']}, {ob['identifier']}"
    a, b = spawn(tm, root, "comment.add", "KG-1", "um", hold=1.5), spawn(tm, root, "comment.add", "KG-1", "dois", hold=1.5)
    (ra, _, ea), (rb, _, eb) = reap(a), reap(b)
    doc, node = graph(root, "KG-1")
    bodies = sorted(c["body"] for c in node["x_task"]["comments"]) if doc else []
    if ra != 0 or rb != 0 or bodies != ["dois", "um"]:
        return f"dois comment.add simultâneos: rc {ra}/{rb}, comentários {bodies} ({ea[:60]} {eb[:60]})"
    # a máquina cheia atrasa um dos dois e eles não se cruzam: repete com pausa maior. Sem a detecção, nenhuma volta dá conflito
    for hold, gap in ((2.0, 0.6), (6.0, 2.0), (15.0, 5.0)):
        t = spawn(tm, root, "status.transition", "KG-1", "Done", hold=hold)
        time.sleep(gap)
        rc, _, err = run(tm, root, "comment.add", "KG-1", "três")
        rt, ot, et = reap(t)
        if rt != 0 or rc != 0:
            break
        root, first = new_root(), True
        for words in (("item.create", "--title", "A"), ("comment.add", "KG-1", "um"), ("comment.add", "KG-1", "dois")):
            first = run(tm, root, *words)[0] == 0 and first
        if not first:
            return "a volta nova da transition sobreposta não montou o card"
    doc, node = graph(root, "KG-1")
    if rc != 0 or rt != 1 or (ot or {}).get("reason") != "conflict":
        return f"transition sobreposta a um comment: comment rc {rc}, transition rc {rt} {str(ot)[:80]} (esperado conflito, sem retry)"
    if node["x_task"]["state"] != "Backlog" or len(node["x_task"]["comments"]) != 3:
        return "a transition recusada gravou, ou o comment sumiu"
    return must_ok(root)


def c_filters(tm):
    root = new_root()
    run(tm, root, "item.create", "--title", "A", "--project", "P1")
    run(tm, root, "item.create", "--title", "B", "--project", "P2")
    run(tm, root, "status.transition", "KG-2", "done")
    for args, want in ((["--state", "Done"], ["KG-2"]), (["--project", "P1"], ["KG-1"]),
                       (["--older-than-days", "1"], []), (["--older-than-days", "0"], ["KG-2", "KG-1"])):
        rc, out, err = run(tm, root, "item.list", *args)
        got = [i["identifier"] for i in (out or {}).get("issues", [])]
        if rc != 0 or got != want:
            return f"item.list {' '.join(args)} devolveu {got} (rc {rc}), esperado {want}"
    return None


def c_body(tm):
    root = new_root()
    run(tm, root, "item.create", "--title", "A")
    f = os.path.join(SCRATCH, "corpo.md")
    open(f, "w", encoding="utf-8").write("corpo do arquivo\ncom acento é")
    rc, _, err = run(tm, root, "comment.add", "KG-1", "--body-file", f)
    rc2, _, err2 = run(tm, root, "comment.add", "KG-1", "--", "--negrito")
    bad = os.path.join(SCRATCH, "ruim.bin")
    open(bad, "wb").write(b"\xff\xfe")
    rc3, _, err3 = run(tm, root, "comment.add", "KG-1", "--body-file", bad)
    rc4, out, _ = run(tm, root, "comment.list", "KG-1")
    bodies = [c["body"] for c in (out or {}).get("comments", [])]
    if rc != 0 or rc2 != 0 or bodies != ["corpo do arquivo\ncom acento é", "--negrito"] or (out or {}).get("count") != 2:
        return f"--body-file rc {rc}, -- rc {rc2}, comentários {bodies!r} ({err[:60]} {err2[:60]})"
    if rc3 != 2 or "Traceback" in err3:
        return f"--body-file não UTF-8 saiu rc {rc3}: {err3[:100]}"
    return None


def c_parity(tm):
    """REGRA 104 sobre a árvore (a cópia tem o layout do repo): executável e declaração com os mesmos verbos."""
    base = os.path.dirname(os.path.dirname(os.path.dirname(tm)))
    p = subprocess.run(["bash", os.path.join(ROOT, ".claude", "validation", "task-manager-executable-check.sh"), base,
                        "--format", "tsv"], capture_output=True, text=True, timeout=120)
    bad = [line for line in p.stdout.splitlines() if "/kg." in line]
    return None if not bad else f"REGRA 104 vermelha para o kg: {bad[0][:160]}"


def _kgnv_tree(tm):
    """A árvore SEM vendor/kg-ssot (o adotante e a porta), copiada da árvore sob teste: tm.sh, env-check.sh e o kg."""
    dst = tempfile.mkdtemp(dir=SCRATCH)
    t = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(t, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "card-node.py", "quota-fallback.py"):
        shutil.copy2(os.path.join(tm, n), os.path.join(t, n))
    for n in ("kg.py", "kg.capabilities.tsv"):
        shutil.copy2(os.path.join(tm, "adapters", n), os.path.join(t, "adapters", n))
    return dst, t


def c_novendor(tm):
    """Sem a kg-ssot vendorizada (SAC-1191): --capabilities com ambiente limpo sai rc 0 com a lista declarada, a REGRA
    104 fica verde na árvore, e o verbo real sai rc 2 nomeando a kg-ssot, sem traceback."""
    dst, t = _kgnv_tree(tm)
    env = {"PATH": os.environ.get("PATH", ""), "HOME": os.environ.get("HOME", "/tmp"), "LC_ALL": "C"}
    p = subprocess.run(["python3", "-I", "-B", os.path.join(t, "adapters", "kg.py"), "--capabilities"],
                       capture_output=True, text=True, env=env, timeout=30, cwd=SCRATCH)
    if p.returncode != 0:
        return f"--capabilities sem a kg-ssot saiu rc {p.returncode}, esperado 0: {p.stderr.strip()[:100]}"
    verbs = set(p.stdout.split())
    decl = set()
    with open(os.path.join(t, "adapters", "kg.capabilities.tsv"), encoding="utf-8") as fh:
        for line in fh:
            f = line.rstrip("\n").split("\t")
            if len(f) > 2 and f[2] == "implemented":
                decl.add(f[0])
    if not verbs or verbs != decl:
        return f"--capabilities sem a kg-ssot listou {sorted(verbs)[:4]}…, e o tsv declara {len(decl)} implementados"
    q = subprocess.run(["bash", os.path.join(ROOT, ".claude", "validation", "task-manager-executable-check.sh"), dst,
                        "--format", "tsv"], capture_output=True, text=True, timeout=120)
    bad = [line for line in q.stdout.splitlines() if "/kg." in line]
    if bad:
        return f"REGRA 104 vermelha para o kg sem a kg-ssot: {bad[0][:140]}"
    rc, _, err = run(t, new_root(), "item.list")
    if rc != 2 or "kg-ssot" not in err or "Traceback" in err:
        return f"item.list sem a kg-ssot saiu rc {rc} ({err[-100:]}), esperado 2 nomeando a kg-ssot, sem traceback"
    return None


SKIP = object()   # o caso não se aplica a este repo: sai «NÃO MEDIDO», nunca verde


def is_source():
    """Portas e plugins só se montam na fonte do framework; no adotante o caso não mede nada."""
    p = subprocess.run(["bash", os.path.join(ROOT, ".claude", "validation", "onion-version.sh")], capture_output=True,
                       text=True, timeout=60, cwd=ROOT)
    return any(line.split() == ["role:", "source"] for line in p.stdout.splitlines())


def c_minidoor(tm):
    """A porta onion-mini com a kg-ssot vendorizada (SAC-1366): o que o manifesto dela leva basta para o provider kg criar
    e listar. O controle tira o yaml_text.py da mesma árvore e tem de sair rc 2 nomeando-o."""
    if not is_source():
        return SKIP
    p = subprocess.run(["bash", os.path.join(ROOT, ".claude", "utils", "adopt", "vendor-manifest.sh"), "--list", "mini"],
                       capture_output=True, text=True, timeout=120, cwd=ROOT)
    files = [f for f in p.stdout.splitlines() if f.startswith(".claude/utils/")]
    if p.returncode != 0 or not files:
        return f"vendor-manifest --list mini saiu rc {p.returncode} com {len(files)} arquivo(s) de utils/: {p.stderr[-100:]}"
    dst = tempfile.mkdtemp(dir=SCRATCH)
    for f in files:
        os.makedirs(os.path.dirname(os.path.join(dst, f)), exist_ok=True)
        shutil.copy2(os.path.join(ROOT, f), os.path.join(dst, f))
    t = os.path.join(dst, ".claude", "utils", "task-manager")
    shutil.copy2(os.path.join(tm, "adapters", "kg.py"), os.path.join(t, "adapters", "kg.py"))
    os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
    os.symlink(VENDOR, os.path.join(dst, "vendor", "kg-ssot", "tools"))
    root = new_root()
    for a in (["item.create", "--title", "porta mini"], ["item.list"]):
        rc, _, err = run(t, root, *a)
        if rc != 0:
            return f"{a[0]} na porta mini saiu rc {rc}: {err[-120:]}"
    os.remove(os.path.join(dst, ".claude", "utils", "kg", "yaml_text.py"))
    rc, _, err = run(t, root, "item.list")
    if rc != 2 or "yaml_text" not in err:
        return f"controle: sem o yaml_text.py o item.list saiu rc {rc} ({err[-100:]}), esperado 2 nomeando-o"
    return None


def one_plugin(name):
    """Monta um plugin e devolve o que falhou nele, ou None. Montagem, armazém e controles são só deste plugin."""
    mkt = os.path.join(ROOT, ".claude", "utils", "marketplace")
    env = {k: v for k, v in os.environ.items() if not k.startswith("ONION_PLUGIN_")}
    dst = tempfile.mkdtemp(dir=SCRATCH)
    p = subprocess.run(["bash", os.path.join(mkt, "assemble-plugin.sh"), os.path.join(mkt, "verticals", f"{name}.manifest.sh"),
                        ROOT, os.path.join(dst, name)], capture_output=True, text=True, timeout=300, env=env, cwd=ROOT)
    t = os.path.join(dst, name, "utils", "task-manager")
    adapter = os.path.join(t, "adapters", "kg.py")
    if p.returncode != 0 or not os.path.isfile(adapter):
        return f"{name}: a montagem saiu rc {p.returncode} sem o adapters/kg.py: {p.stderr[-120:]}"
    os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
    os.symlink(VENDOR, os.path.join(dst, "vendor", "kg-ssot", "tools"))
    root = new_root()
    for a in (["item.create", "--title", "plugin"], ["item.list"]):
        rc, _, err = run(t, root, *a)
        if rc != 0:
            return f"{name}: {a[0]} saiu rc {rc}: {err[-160:]}"
    src = open(adapter, encoding="utf-8").read()
    good = 'YAML_TEXT = HERE.parents[1] / "kg" / "yaml_text.py"'
    if src.count(good) != 1:
        return f"{name}: a âncora do mutante sumiu do adapter ({src.count(good)}×)"
    with open(adapter, "w", encoding="utf-8") as fh:
        fh.write(src.replace(good, 'YAML_TEXT = REPO / ".claude" / "utils" / "kg" / "yaml_text.py"'))
    if run(t, root, "item.list")[0] == 0:
        return f"{name}, mutante: procurar em .claude/ dentro do plugin não reprovou"
    with open(adapter, "w", encoding="utf-8") as fh:
        fh.write(src)
    os.remove(os.path.join(dst, name, "utils", "kg", "yaml_text.py"))
    rc, _, err = run(t, root, "item.list")
    if rc != 2 or "yaml_text" not in err or "Traceback" in err:
        return f"{name}, controle: sem o yaml_text.py saiu rc {rc} ({err[-120:]}), esperado 2 nomeando-o"
    return None


def c_plugin(tm):
    """Os plugins que levam o provider (SAC-1366): montados de verdade, com a kg-ssot onde a mensagem do adapter manda,
    criam e listam. No plugin não há .claude/, e o montador reescreve todo caminho .claude/ que o arquivo cite."""
    if not is_source():
        return SKIP
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
        bad = [w for w in ex.map(one_plugin, ("onion", "onion-engineering", "onion-product")) if w]
    return "; ".join(bad) or None


CASES = [
    ("create", "item.create grava o card no grafo, lido por fora do adapter, e o armazém passa no contrato e no gate", c_create),
    ("roundtrip", "ida e volta sem perda: create + comment.add voltam iguais no item.read, no item.list e no grafo", c_roundtrip),
    ("numtext", "título, comentário, autor, projeto e descrição com forma de número voltam texto no leitor do contrato", c_numtext),
    ("transition", "status.transition grava estado, status do contrato e histórico; estado desconhecido sai rc 2", c_transition),
    ("conflict", "sha velho no --expected-sha256 dá conflito rc 1 e nada é gravado", c_conflict),
    ("list", "item.list filtra por state.type, ordena do mais novo e marca truncated no --limit", c_list_filter),
    ("parent", "subtarefa exige mãe existente e aparece no subtask_list", c_parent),
    ("priority", "priority.set muda o card já criado e volta em toda leitura; inválido sai rc 2 sem gravar (SAC-1723)", c_priority),
    ("points", "estimate.points grava e volta em toda leitura; inválido sai rc 2 sem gravar; --clear remove (SAC-1592)", c_points),
    ("recipe", "a receita do progress-derivation.md pondera, e card inexistente falha em vez de virar «nenhuma subtask» (SAC-1592)", c_recipe),
    ("stateless_read", "card sem state: no disco sai no item.read dele com state nulo, rc 0", c_stateless_read),
    ("stateless_list", "card sem state: no disco sai no item.list com state nulo, e os filtros de estado o pulam", c_stateless_list),
    ("root", "sem KG_TASKS_ROOT, ou com caminho relativo, sai rc 2 sem tocar disco", c_root),
    ("inrepo", "KG_TASKS_ROOT dentro de repo git sai rc 2 sem criar pasta: o armazém nunca entra na varredura do repo", c_inrepo),
    ("strict", "id com quebra de linha, dias fora da escala, mãe vazia e busca com limite < 1 saem rc 2; sem mudança com sha velho é conflito", c_strict),
    ("history", "histórico do armazém real: evento → blob com sha que confere, seq contínuos, cabeça = última versão; blob apagado, adulterado e buraco no seq reprovam", c_history),
    ("concurrency", "processos sobrepostos: 2 creates e 2 comments entram (retry); a transition sobreposta dá conflito sem retry", c_concurrency),
    ("filters", "item.list filtra por --state, --project e --older-than-days", c_filters),
    ("body", "comment.add por --body-file e depois de --; arquivo não UTF-8 sai rc 2 sem traceback", c_body),
    ("parity", "REGRA 104 verde para o kg (executável e declaração listam os mesmos verbos)", c_parity),
    ("novendor", "sem a kg-ssot vendorizada: --capabilities rc 0 com a lista, REGRA 104 verde, verbo real rc 2 sem traceback", c_novendor),
    ("minidoor", "a porta onion-mini com a kg-ssot vendorizada cria e lista: o manifesto dela leva o yaml_text.py", c_minidoor),
    ("plugin", "os plugins com o provider kg, montados e com a kg-ssot, criam e listam; sem o yaml_text.py, rc 2 sem traceback", c_plugin),
]

# (âncora no kg.py, substituição, caso que TEM de reprovar)
MUTANTS = [
    ('           "state": sub_state(xt.get("state")),', '           "state": sub_state(xt["state"]),', "stateless_read"),
    ('           "state": sub_state(xt.get("state")),', '           "state": sub_state(xt["state"]),', "stateless_list"),
    ('        if o.get("state") and (v["state"] or {}).get("name", "").lower() != o["state"].lower():',
     '        if o.get("state") and v["state"]["name"].lower() != o["state"].lower():', "stateless_list"),
    ('        if types and (v["state"] or {}).get("type") not in types:',
     '        if types and v["state"]["type"] not in types:', "stateless_list"),
    ('    if not isinstance(nodes, list):  # vazio, texto solto, lista na raiz: YAML válido com a forma errada\n',
     '    if False:\n', "strict"),
    ('            a.encode("utf-8")\n', '            pass\n', "strict"),
    ('    if expected is not None and not SHA_RE.fullmatch(expected):\n', '    if False:\n', "strict"),
    ('        if "older_than_days" in o and not NUM_RE.fullmatch(o["older_than_days"]):\n', '        if False:\n', "strict"),
    ('    if ".git" in pathlib.PurePath(root).parts:\n', '    if False:\n', "strict"),
    ('    except yaml.YAMLError as exc:\n', '    except KeyError as exc:\n', "strict"),
    ('    if not isinstance(key, str) or not KEY_RE.fullmatch(key):\n',
     '    if not isinstance(key, str) or not KEY_RE.match(key):\n', "strict"),
    ('    if days is not None and not 0 <= days <= 36500:\n', '    if False:\n', "strict"),
    ('            if expected and expected != sha:\n', '            if False:\n', "strict"),
    ('    if parent is not None:\n', '    if parent:\n', "strict"),
    ('        return kg_store.VersionedStore(root, init=True)\n',
     '        os.makedirs(root, exist_ok=True)\n        return kg_store.VersionedStore(root, init=True)\n', "inrepo"),
    ('        res = st.write(name_of(key), dump(doc), message=f"tm item.create {key}", expected_sha256=kg_store.NEW)\n',
     '        res = {"written": True, "sha256": "0" * 64, "ref": 0, "reason": None}\n', "create"),
    ('            node["narrative"] = o["description"]\n        xt = {', '            pass\n        xt = {', "roundtrip"),
    ('        cs.append({"at": ts, "body": body,', '        [].append({"at": ts, "body": body,', "roundtrip"),
    ('        node["status"] = STATES[state][1]\n', '        pass\n', "transition"),
    ('            res = write(st, key, doc, message, expected or sha)', '            res = write(st, key, doc, message, None)', "conflict"),
    ('        if types and (v["state"] or {}).get("type") not in types:', '        if False:', "list"),
    ('        load(st, parent)  # a mãe precisa existir', '        pass', "parent"),
    ('    if not os.path.isabs(root):', '    if False:', "root"),
    ('    if not 0 <= prio <= 4:', '    if prio < 0:', "root"),
    ('    return mutate(pos[0], change, f"tm comment.add {pos[0]}", retry=True)',
     '    return mutate(pos[0], change, f"tm comment.add {pos[0]}", retry=False)', "concurrency"),
    ('    return mutate(key, change, f"tm status.transition {key} -> {state}", expected=o.get("expected_sha256"))',
     '    return mutate(key, change, f"tm status.transition {key} -> {state}", expected=o.get("expected_sha256"), retry=True)',
     "concurrency"),
    ('    for attempt in range(1, retries() + 1):', '    for attempt in range(1, 2):', "concurrency"),
    ('        if o.get("state") and (v["state"] or {}).get("name", "").lower() != o["state"].lower():', '        if False:', "filters"),
    ('        if o.get("project") and (v["project"] or {}).get("name") != o["project"]:', '        if False:', "filters"),
    ('        if before and (v["updatedAt"] or "") >= before:', '        if before and (v["updatedAt"] or "") < before:', "filters"),
    ('        except (OSError, UnicodeDecodeError) as exc:', '        except OSError as exc:', "body"),
    ('        if a == "--":', '        if False:', "body"),
    ('        subs = [(k, n) for k, n in all_cards(st) if n["x_task"].get("parent") == key]',
     '        subs = []', "parent"),
    ('            {"identifier": k, "title": n.get("label", ""), "state": sub_state(n["x_task"].get("state")),\n',
     '            {"identifier": k,\n', "parent"),
    ('            {"identifier": k, "title": n.get("label", ""), "state": sub_state(n["x_task"].get("state")),\n',
     '            {"identifier": k, "title": n.get("label", ""), "state": sub_state(n["x_task"]["state"]),\n', "parent"),
    ('sem entrada falsa no histórico\n            return UNCHANGED\n', 'sem entrada falsa no histórico\n            pass\n', "transition"),
    # SAC-1723: a prioridade
    ('== want:\n            return UNCHANGED\n', '== want:\n            pass\n', "priority"),
    ('        node["x_task"]["priority"] = want\n', '        pass\n', "priority"),
    ('    if raw not in PRIORITIES and raw not in ("0", "1", "2", "3", "4"):\n', '    if raw not in PRIORITIES and not raw.strip().isdigit():\n', "priority"),
    ('        if node["x_task"].get("priority", 0) == want:\n', '        if False:\n', "priority"),
    ('-> {want}", expected=o.get("expected_sha256"))', '-> {want}")', "priority"),
    ('        node["x_task"]["priority"] = want\n', '        node["x_task"].update(priority=want, comments=[])\n', "priority"),
    ('"medium": 3, "low"', '"medium": 2, "low"', "priority"),
    ('not in ("0", "1", "2", "3", "4")', 'not in ("1", "2", "3", "4")', "priority"),
    ('not in ("0", "1", "2", "3", "4")', 'not in ("0", "1", "2", "4")', "priority"),
    ('"high": 2, "normal": 3', '"high": 3, "normal": 3', "priority"),
    # SAC-1592: os pontos
    ('f"tm estimate.points {pos[0]}", expected=o.get("expected_sha256"))', 'f"tm estimate.points {pos[0]}")', "points"),
    ('            xt["estimate"] = points\n', '            pass\n', "points"),
    ('"estimate": xt.get("estimate"),', '"estimate": None,', "points"),
    ('             "estimate": n["x_task"].get("estimate")}\n', '             "estimate": None}\n', "points"),
    ('    if not o.get("clear") and not POINTS_RE.fullmatch(pos[1]):\n', '    if False:\n', "points"),
    ('POINTS_RE.fullmatch(pos[1])', 'POINTS_RE.match(pos[1])', "points"),
    ('            xt.pop("estimate", None)\n', '            pass\n', "points"),
    ('        print("\\n".join(CAPABILITIES))', '        print("\\n".join(CAPABILITIES + ["item.archive"]))', "parity"),
    ('               "edges": [{"from": nid, "to": f"{nid}_BOARD", "edge_type": "TRACES_TO"}]}',
     '               "edges": []}', "create"),
    ('Dumper=yaml_text.TextSafeDumper', 'Dumper=yaml.SafeDumper', "numtext"),
    # aspas em tudo: o texto voltaria texto, mas o id e a prioridade mudariam de forma
    ('Dumper=yaml_text.TextSafeDumper', 'Dumper=yaml_text.TextSafeDumper, default_style="\'"', "numtext"),
    # SAC-1191: o armazém carrega depois do --capabilities. O defeito de volta (import no topo do módulo), a carga antes
    # do --capabilities e o verbo real sem carga mordem o (novendor).
    ('kg_store = yaml = yaml_text = LOADER = None\n',
     'kg_store = yaml = yaml_text = LOADER = None\nsys.path.insert(0, str(REPO / "vendor" / "kg-ssot" / "tools"))\nimport kg_store\n',
     "novendor"),
    ('def main(argv):\n    if argv[:1] == ["--capabilities"]:',
     'def main(argv):\n    load_store()\n    if argv[:1] == ["--capabilities"]:', "novendor"),
    ('        return 2\n    load_store()\n    try:\n', '        return 2\n    try:\n', "novendor"),
]


def copy_tree(dst):
    """A árvore mínima com o layout do repo: o kg.py acha o vendor por parents[3] e a REGRA 104 lê adapters/."""
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py", "card-node.py", "quota-fallback.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    for n in ("kg.py", "kg.capabilities.tsv"):
        shutil.copy2(os.path.join(TM_DIR, "adapters", n), os.path.join(tm, "adapters", n))
    os.makedirs(os.path.join(dst, ".claude", "utils", "kg"))
    shutil.copy2(os.path.join(ROOT, ".claude", "utils", "kg", "yaml_text.py"), os.path.join(dst, ".claude", "utils", "kg"))
    os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
    os.symlink(VENDOR, os.path.join(dst, "vendor", "kg-ssot", "tools"))
    return tm


BATCH = 4   # mutantes por lote: o caso com muitos mutantes se reparte entre as faixas


def lanes():
    raw = os.environ.get("TM_KG_BENCH_LANES", "")
    if raw:
        if not raw.isdigit() or not 1 <= int(raw) <= 16:
            sys.exit(f"task-manager-kg-bench: TM_KG_BENCH_LANES inválido: {raw!r} (1 a 16)")
        return int(raw)
    cores = len(os.sched_getaffinity(0)) if hasattr(os, "sched_getaffinity") else os.cpu_count() or 1
    return max(1, min(4, cores))


def die_with_parent(parent):
    """A faixa morre com o pai, até no SIGKILL dele: o SIGTERM só no pai deixava 4 processos vivos (medido em 2026-12-26).
    É do Linux (prctl); fora dele a faixa órfã fica, e este caso não está curado."""
    if not sys.platform.startswith("linux"):
        return
    ctypes.CDLL(None).prctl(1, signal.SIGKILL)   # 1 = PR_SET_PDEATHSIG
    if os.getppid() != parent:                   # o pai morreu antes do prctl
        os._exit(1)


def my_children():
    """Os filhos diretos deste processo, pelo /proc: o 2º campo do stat pode ter espaço e parêntese, por isso o rsplit."""
    kids, me = [], str(os.getpid())
    for f in glob.glob("/proc/[0-9]*/stat"):
        try:
            with open(f, encoding="utf-8", errors="replace") as fh:
                if fh.read().rsplit(")", 1)[1].split()[1] == me:
                    kids.append(int(f.split("/")[2]))
        except (OSError, IndexError):
            continue
    return kids


def stop(signum, _frame):
    """SIGTERM no pai: mata as faixas E o que elas lançaram, apaga a pasta temporária e sai como quem morreu do sinal.
    Sem os netos (tm.sh, assemble-plugin.sh) a pasta sobrava: eles seguiam escrevendo durante o rmtree. O finally não roda aqui."""
    if sys.platform.startswith("linux"):
        ctypes.CDLL(None).prctl(36, 1)   # 36 = PR_SET_CHILD_SUBREAPER: morta a faixa, os filhos dela passam a ser meus
        limit = time.monotonic() + 10
        while time.monotonic() < limit:
            kids = my_children()
            for pid in kids:
                try:
                    os.kill(pid, signal.SIGKILL)
                    os.waitpid(pid, 0)
                except (ProcessLookupError, ChildProcessError):
                    pass
            if not kids:
                break
    else:
        for lane in multiprocessing.active_children():
            lane.kill()
            lane.join(5)
    shutil.rmtree(SCRATCH, ignore_errors=True)
    os._exit(128 + signum)


def lane_start(parent, pid):
    """Cada faixa escreve só na pasta dela: os casos usam nomes fixos (corpo.md, card-nodes) dentro do SCRATCH."""
    global SCRATCH
    signal.signal(signal.SIGTERM, signal.SIG_DFL)   # o fork herda o tratador do pai, que apagaria a pasta de todos
    die_with_parent(pid)
    SCRATCH = tempfile.mkdtemp(prefix="lane-", dir=parent)


def lane_case(i):
    began = time.monotonic()
    why = CASES[i][2](TM_DIR)
    return ("skip" if why is SKIP else why), time.monotonic() - began   # o SKIP não atravessa processos: vira texto


def lane_batch(job):
    """Um lote de mutantes do mesmo caso, na cópia dele → (o que reprovou na cópia limpa, [(índice, matou, linha)])."""
    want, idx = job
    fn = next(c[2] for c in CASES if c[0] == want)
    cp = copy_tree(os.path.join(tempfile.mkdtemp(dir=SCRATCH), "copy"))
    dirty = fn(cp)
    if dirty:
        return f"({want}) {dirty}", []
    target, rows = os.path.join(cp, "adapters", "kg.py"), []
    with open(target, encoding="utf-8") as fh:
        src = fh.read()
    for i in idx:
        old, new, _ = MUTANTS[i]
        if src.count(old) != 1:
            rows.append((i, False, f"mutante não aplicou (âncora {src.count(old)}×): {old.strip()[:60]!r} → ({want})"))
            continue
        with open(target, "w", encoding="utf-8") as fh:
            fh.write(src.replace(old, new))
        why = fn(cp)
        if not why:
            rows.append((i, False, f"mutante NÃO morde: ({want}) segue verde com a cura revertida: {' '.join(old.split())[:70]}"))
            continue
        note = ""
        if want == "create" and "write" in old and not c_parity(cp):
            note = " — e a REGRA 104 segue VERDE nele: a paridade não vê o card que não nasce"
        rows.append((i, True, f"ok   mutante morde → ({want}) reprova [{' '.join(old.split())[:50]}]: {' '.join(why.split())[:90]}{note}"))
    return None, rows


def main():
    fails, oks, skips, killed, clean_bad, cost = [], 0, 0, 0, [], {}
    try:
        n = lanes()
        signal.signal(signal.SIGTERM, stop)
        with concurrent.futures.ProcessPoolExecutor(n, mp_context=multiprocessing.get_context("fork"),
                                                    initializer=lane_start, initargs=(SCRATCH, os.getpid())) as ex:
            for (cid, desc, _), (why, took) in zip(CASES, ex.map(lane_case, range(len(CASES)))):
                cost[cid] = took
                if why == "skip":
                    skips += 1
                    print(f"NÃO MEDIDO ({cid}): só a fonte do framework monta portas e plugins")
                elif why:
                    fails.append(f"({cid}) {desc}: {why}")
                else:
                    oks += 1
                    print(f"ok   ({cid}) {desc}")
            jobs = []
            for want in dict.fromkeys(m[2] for m in MUTANTS):
                idx = [i for i, m in enumerate(MUTANTS) if m[2] == want]
                jobs += [(want, idx[k:k + BATCH]) for k in range(0, len(idx), BATCH)]
            jobs.sort(key=lambda j: -cost[j[0]] * (len(j[1]) + 1))   # o lote mais caro primeiro, pelo tempo medido agora
            rows = []
            for dirty, got in ex.map(lane_batch, jobs):
                clean_bad += [dirty] if dirty else []
                rows += got
        if clean_bad:
            fails.append("cópia limpa NÃO ficou verde no arranjo dos mutantes — nenhum mutante conta: " + "; ".join(clean_bad))
        else:
            print(f"ok   cópia limpa verde nos {len(jobs)} lotes de mutantes, em {n} faixa(s)")
            for _, dead, line in sorted(rows):
                killed += dead
                print(line) if dead else fails.append(line)
    finally:
        shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print("\nFALHA (%d):\n- %s" % (len(fails), "\n- ".join(fails)))
    print(f"\ntask-manager-kg-bench: {oks}/{len(CASES) - skips} caso(s) verdes, {skips} não medido(s); {killed}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'VERMELHA' if clean_bad else 'verde'}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
