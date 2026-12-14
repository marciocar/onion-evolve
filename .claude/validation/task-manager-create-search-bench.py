#!/usr/bin/env python3
"""Bancada do portão «buscar antes de abrir card» do `tm.sh item.create` (SAC-1233). LOCAL e sem rede.

Roda pela família run_task_manager_create_search_selftests do lint-selftest.sh. Cada caso monta, num diretório
temporário, a árvore mínima (tm.sh, env-check.sh, create-search-gate.py e o executável do provider `kg`, com a kg-ssot
vendorizada por symlink e o .claude/validation do repo por symlink, de onde vem o kg-corpus-grep) e chama o `tm.sh` de
verdade, com o cwd num repo git descartável que tem UM grafo. O recibo da busca vai para um XDG_STATE_HOME temporário.
Os casos de falha e de executável sem busca trocam o kg.py por um executável FALSO (STUB_MODE) que registra o create.

O que a bancada prova: com candidato, recusa e lista (cards e grafos); sem candidato, recusa e pede o --no-match; o
--no-match e o --related gravam no corpo; o --no-match sem ter visto a busca recusa quando há candidato; busca que
falha sai rc 2 sem criar (falha fechada); executável sem search.query declara a lacuna; subtask_create fica fora.
O que NÃO prova: a qualidade da busca no Linear real (medida à parte em 2026-12-14, registrada no card).

Três partes, no molde das bancadas do task manager:
  1. CASOS: pelo tm.sh, um por comportamento;
  2. CÓPIA LIMPA: a árvore copiada roda os casos-alvo dos mutantes e TEM de ficar verde antes de qualquer mutante contar;
  3. MUTANTES: cada um reverte UMA cura na cópia e EXIGE que o caso dela reprove (o primeiro é «sem a busca»).
Saída: `ok   …` por caso verde, `FALHA (n):` no fim com `- …` por vermelho; última linha com as contagens; rc 0 ou 1.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = (sys.argv[1] if len(sys.argv) > 1 else
        subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or os.getcwd())
ROOT = os.path.abspath(ROOT)
TM_DIR = os.path.join(ROOT, ".claude", "utils", "task-manager")
VENDOR = os.path.join(ROOT, "vendor", "kg-ssot", "tools")
SCRATCH = tempfile.mkdtemp(prefix="tm-create-search-bench-")

SEED_TITLE = "Portão de busca no catálogo de cartões"
GRAPH = """meta:
  id: bancada-busca
nodes:
  - id: Q_ORQUIDEA_VIOLETA
    node_type: question
    status: open
    label: "Orquídea violeta no jardim suspenso da bancada"
edges: []
"""
STUB = r'''import json, os, sys
mode = os.environ.get("STUB_MODE", "ok")
a = sys.argv[1:]
if a == ["--capabilities"]:
    print("item.create" if mode == "nosearch" else "item.create\nsearch.query")
    sys.exit(0)
if a[:1] == ["search.query"]:
    if mode == "fail":
        print("tm (stub): rede fora", file=sys.stderr)
        sys.exit(1)
    print(json.dumps({"query": a[1], "count": 0, "issues": []}))
    sys.exit(0)
if a[:1] == ["item.create"]:
    with open(os.environ["STUB_LOG"], "a", encoding="utf-8") as fh:
        fh.write(json.dumps(a) + "\n")
    print(json.dumps({"identifier": "STUB-1"}))
    sys.exit(0)
print("tm (stub): verbo fora", file=sys.stderr)
sys.exit(2)
'''


def build_tree(dst, stub=False):
    """Árvore mínima com o layout do repo. Devolve o caminho do task-manager copiado."""
    tm = os.path.join(dst, ".claude", "utils", "task-manager")
    os.makedirs(os.path.join(tm, "adapters"))
    for n in ("tm.sh", "env-check.sh", "create-search-gate.py"):
        shutil.copy2(os.path.join(TM_DIR, n), os.path.join(tm, n))
    if stub:
        with open(os.path.join(tm, "adapters", "kg.py"), "w", encoding="utf-8") as fh:
            fh.write(STUB)
    else:
        for n in ("kg.py", "kg.capabilities.tsv"):
            shutil.copy2(os.path.join(TM_DIR, "adapters", n), os.path.join(tm, "adapters", n))
        os.makedirs(os.path.join(dst, "vendor", "kg-ssot"))
        os.symlink(VENDOR, os.path.join(dst, "vendor", "kg-ssot", "tools"))
    os.symlink(os.path.join(ROOT, ".claude", "validation"), os.path.join(dst, ".claude", "validation"))
    return tm


class World:
    """Um mundo por caso: árvore, armazém kg, repo de grafos (o cwd) e o estado do recibo."""

    def __init__(self, tm=None, stub=None):
        self.base = tempfile.mkdtemp(dir=SCRATCH)
        self.tm = tm or build_tree(os.path.join(self.base, "tree"), stub=bool(stub))
        self.store = os.path.join(self.base, "store")
        self.state = os.path.join(self.base, "state")
        self.log = os.path.join(self.base, "stub.log")
        self.stub = stub
        self.repo = os.path.join(self.base, "repo")
        os.makedirs(os.path.join(self.repo, "docs", "graph"))
        with open(os.path.join(self.repo, "docs", "graph", "bancada-busca.kg.yaml"), "w", encoding="utf-8") as fh:
            fh.write(GRAPH)
        git = ["git", "-C", self.repo, "-c", "user.email=bench@local", "-c", "user.name=bench"]
        for a in (["init", "-q"], ["add", "."], ["commit", "-qm", "grafo"]):
            subprocess.run(git + a, capture_output=True, check=True)

    def run(self, *args, direct=False):
        env = {k: v for k, v in os.environ.items()
               if not k.startswith(("LINEAR_", "TM_", "CLICKUP_", "KG_TASKS", "ONION_KG_CORPUS", "STUB_"))}
        env.update({"TASK_MANAGER_PROVIDER": "kg", "TM_ENV_FILE": os.path.join(self.base, "nao-existe.env"),
                    "LC_ALL": "C.UTF-8", "KG_TASKS_ROOT": self.store, "XDG_STATE_HOME": self.state,
                    "STUB_LOG": self.log})
        if self.stub:
            env["STUB_MODE"] = self.stub
        try:
            # direct=True semeia pelo executável, sem o portão: a semente não é o objeto sob teste, e assim o
            # mutante «sem a busca» morde pela asserção do caso, não por a semente quebrar
            cmd = (["python3", "-I", "-B", os.path.join(self.tm, "adapters", "kg.py")] if direct
                   else ["bash", os.path.join(self.tm, "tm.sh")])
            p = subprocess.run([*cmd, *args], capture_output=True, text=True,
                               errors="replace", env=env, timeout=120, cwd=self.repo)
        except subprocess.TimeoutExpired:
            return 124, None, "timeout"
        try:
            out = json.loads(p.stdout) if p.stdout.strip() else None
        except ValueError:
            out = None
        return p.returncode, out, p.stderr.strip()

    def seed(self):
        rc, out, err = self.run("item.create", "--title", SEED_TITLE, direct=True)
        if rc != 0:
            raise RuntimeError(f"semente rc {rc}: {err[:150]}")

    def cards(self):
        rc, out, err = self.run("item.list", "--with-description")
        if rc != 0 or not isinstance(out, dict):
            raise RuntimeError(f"item.list rc {rc}: {err[:150]}")
        return out.get("issues", [])

    def stub_creates(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log, encoding="utf-8") as fh:
            return [json.loads(line) for line in fh if line.strip()]


def desc_of(w, title):
    row = next((c for c in w.cards() if c.get("title") == title), None)
    return None if row is None else (row.get("description") or "")


# ── casos ────────────────────────────────────────────────────────────────────
def c_candidate(tm=None):
    w = World(tm)
    w.seed()
    rc, out, err = w.run("item.create", "--title", "Catálogo de cartões com portão novo")
    if rc != 1:
        return f"título com candidato saiu rc {rc}, esperado 1 ({err[:120]})"
    ids = [c["id"] for c in ((out or {}).get("candidates") or {}).get("task_manager", [])]
    if "KG-1" not in ids or "KG-1" not in err:
        return f"o candidato KG-1 não foi listado (stdout {ids}, stderr {err[:120]!r})"
    if len(w.cards()) != 1:
        return "o portão recusou e mesmo assim o card foi criado"
    return ""


def c_graph_candidate(tm=None):
    w = World(tm)
    rc, out, err = w.run("item.create", "--title", "Orquídea violeta suspensa")
    graphs = [c["id"] for c in ((out or {}).get("candidates") or {}).get("graphs", [])]
    if rc != 1 or "bancada-busca#Q_ORQUIDEA_VIOLETA" not in graphs:
        return f"o nó do grafo não virou candidato: rc {rc}, grafos {graphs} ({err[:120]})"
    return ""


def c_no_candidate(tm=None):
    w = World(tm)
    w.seed()
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    cands = (out or {}).get("candidates") or {}
    if rc != 1 or cands.get("task_manager") or cands.get("graphs"):
        return f"sem candidato tem de sair rc 1 e lista vazia: rc {rc}, {cands}"
    if "--no-match" not in ((out or {}).get("cure") or ""):
        return f"a cura não pede o --no-match: {(out or {}).get('cure')!r}"
    if len(w.cards()) != 1:
        return "sem --no-match o card foi criado"
    return ""


def c_no_match_writes(tm=None):
    w = World(tm)
    t = "Zebra xilofone quântico"
    w.run("item.create", "--title", t)
    rc, out, err = w.run("item.create", "--title", t, "--description", "corpo", "--no-match", "zebra xilofone")
    d = desc_of(w, t)
    if rc != 0 or d is None or not d.startswith("corpo\n\n") or "Busca antes de abrir: zebra xilofone" not in d:
        return f"--no-match não criou ou não gravou a busca: rc {rc}, corpo {d!r} ({err[:120]})"
    return ""


def c_no_match_unseen(tm=None):
    w = World(tm)
    w.seed()
    t = "Catálogo de cartões com portão novo"
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "catálogo")
    if rc != 1 or desc_of(w, t) is not None or "ainda não viu" not in ((out or {}).get("reason") or ""):
        return f"--no-match sem ter visto a busca, com candidato, tem de recusar: rc {rc} ({err[:120]})"
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "catálogo cartões")
    d = desc_of(w, t)
    if rc != 0 or not d or "Candidatos vistos e descartados: KG-1" not in d:
        return f"com o recibo, o --no-match cria e grava os descartados: rc {rc}, corpo {d!r} ({err[:120]})"
    return ""


def c_receipt_consumed(tm=None):
    w = World(tm)
    t = "Zebra xilofone quântico"
    w.run("item.create", "--title", t)
    rc, _, err = w.run("item.create", "--title", t, "--no-match", "zebra")
    if rc != 0:
        return f"o 1º --no-match devia criar: rc {rc} ({err[:120]})"
    rc, out, err = w.run("item.create", "--title", t, "--no-match", "zebra")
    ids = [c["id"] for c in ((out or {}).get("candidates") or {}).get("task_manager", [])]
    if rc != 1 or "KG-1" not in ids or len(w.cards()) != 1:
        return f"repetir o mesmo --no-match tem de buscar de novo e achar o card que nasceu: rc {rc}, {ids}, cards {len(w.cards())}"
    return ""


def c_ambiguous_args(tm=None):
    w = World(tm)
    for args, why in ((["--title", "zzqq wwkk", "--title", "Zebra xilofone quântico", "--no-match", "x"], "--title repetido"),
                      (["--title=Zebra xilofone quântico", "--no-match", "x"], "--title=valor"),
                      (["--title", "--algo", "--no-match", "x"], "título que começa com --"),
                      (["--title", "Zebra xilofone", "--description", "a", "--description", "b", "--related", "KG-9"], "--description repetida")):
        rc, _, err = w.run("item.create", *args)
        if rc != 2:
            return f"{why}: rc {rc}, esperado 2 ({err[:100]})"
    if w.cards():
        return f"argumento ambíguo criou card: {[c['title'] for c in w.cards()]}"
    return ""


def c_state_unwritable(tm=None):
    w = World(tm)
    with open(w.state, "w", encoding="utf-8") as fh:   # um ARQUIVO onde o recibo quer um diretório
        fh.write("x")
    rc, _, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or "LACUNA" not in err or w.cards():
        return f"estado sem escrita tem de sair rc 2 com a LACUNA e nada criado: rc {rc}, cards {len(w.cards())} ({err[:120]})"
    return ""


def c_related(tm=None):
    w = World(tm)
    w.seed()
    t = "Catálogo de cartões com portão novo"
    rc, out, err = w.run("item.create", "--title", t, "--related", "KG-1,grafo#NO_X")
    d = desc_of(w, t)
    if rc != 0 or d != "Relacionados (busca antes de abrir): KG-1, grafo#NO_X":
        return f"--related não gravou a relação: rc {rc}, corpo {d!r} ({err[:120]})"
    rc, _, _ = w.run("item.create", "--title", "Outro", "--related", "KG-1;rm -rf")
    if rc != 2:
        return f"--related com id inválido saiu rc {rc}, esperado 2"
    return ""


def c_search_fails(tm=None):
    w = World(tm, stub="fail")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    rc2, _, err2 = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    if rc != 2 or rc2 != 2 or "LACUNA" not in err or "LACUNA" not in err2:
        return f"busca que falha tem de sair rc 2 com a LACUNA: rc {rc}/{rc2} ({err[:100]} | {err2[:100]})"
    if w.stub_creates():
        return f"busca falhou e o card foi criado (falha aberta): {w.stub_creates()}"
    return ""


def c_no_search_capability(tm=None):
    w = World(tm, stub="nosearch")
    rc, out, err = w.run("item.create", "--title", "Zebra xilofone quântico")
    gaps = (out or {}).get("gaps") or []
    if rc != 1 or not any("search.query" in g for g in gaps) or "lacuna" not in err:
        return f"executável sem search.query: rc {rc}, lacunas {gaps} ({err[:120]})"
    rc, _, err = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
    made = w.stub_creates()
    if rc != 0 or not made or "Lacuna da busca" not in json.dumps(made, ensure_ascii=False):
        return f"--no-match sem search.query tem de criar com a lacuna no corpo: rc {rc}, {made} ({err[:120]})"
    return ""


def c_subtask_out_of_scope(tm=None):
    w = World(tm)
    w.seed()
    rc, out, err = w.run("hierarchy.subtask_create", "KG-1", "--title", "Filha do catálogo de cartões")
    if rc != 0:
        return f"subtask_create fica fora do portão (a mãe é a relação): rc {rc} ({err[:120]})"
    return ""


CASES = [
    ("candidate", "título com candidato nos cards: rc 1, lista o id, nada criado", c_candidate),
    ("graph", "título com candidato nos grafos: o nó vira candidato", c_graph_candidate),
    ("nocand", "sem candidato: rc 1 e a cura pede o --no-match", c_no_candidate),
    ("nomatch", "--no-match depois da busca cria e grava «Busca antes de abrir»", c_no_match_writes),
    ("unseen", "--no-match sem ter visto a busca recusa com candidato; com o recibo grava os descartados", c_no_match_unseen),
    ("related", "--related grava a relação no corpo; id inválido sai rc 2", c_related),
    ("consumed", "o recibo vale uma criação: repetir o --no-match busca de novo e acha o card que nasceu", c_receipt_consumed),
    ("ambiguous", "--title/--description repetidos, --title=valor e título que começa com -- saem rc 2 sem criar", c_ambiguous_args),
    ("unwritable", "estado sem escrita: rc 2 com a LACUNA, nada criado", c_state_unwritable),
    ("fails", "busca que falha: rc 2 com a LACUNA e nada criado (falha fechada)", c_search_fails),
    ("nosearch", "executável sem search.query: lacuna declarada, e o --no-match a grava no corpo", c_no_search_capability),
    ("subtask", "hierarchy.subtask_create fica fora do portão", c_subtask_out_of_scope),
]

# Cada mutante reverte UMA cura na cópia (arquivo, trecho original, trecho mutado) e exige que o caso dele reprove.
MUTANTS = [
    ("sem a busca", "tm.sh", 'if [ "$1" = "item.create" ]; then', 'if false; then', "candidate"),
    ("busca nos cards ignorada", "create-search-gate.py", '        for h in (data.get("issues") or data.get("tasks") or []):',
     '        for h in []:', "candidate"),
    ("busca nos grafos ignorada", "create-search-gate.py", '        hits = json.loads(r.stdout).get("hits") or []',
     '        hits = []', "graph"),
    ("sem candidato cria direto", "create-search-gate.py",
     '    refuse(rec, "nenhum candidato nos cards nem nos grafos',
     '    os.execvp(*_exec(kind, exe, ["item.create", *args]))\n    refuse(rec, "nenhum candidato nos cards nem nos grafos', "nocand"),
    ("falha aberta", "create-search-gate.py", '        die(f"LACUNA: a busca falhou', '        return {"title": title, "terms": terms, "task_manager": [], "graphs": [], "gaps": []}\n        die(f"LACUNA: a busca falhou', "fails"),
    ("--no-match sem recibo", "create-search-gate.py", "        if cands and not seen_before:", "        if False:", "unseen"),
    ("recibo reusado", "create-search-gate.py", "        consume_receipt(rpath)\n", "", "consumed"),
    ("--title repetido aceito", "create-search-gate.py", "    if len(hits) > 1:", "    if False:", "ambiguous"),
    ("recibo sem escrita derruba", "create-search-gate.py", "    except OSError as e:\n        die(f\"LACUNA: não consegui gravar", "    except ImportError as e:\n        die(f\"LACUNA: não consegui gravar", "unwritable"),
    ("--no-match não grava", "create-search-gate.py", '        os.execvp(*_exec(kind, exe, ["item.create", *with_footer(args, footer)]))\n    rec = search(',
     '        os.execvp(*_exec(kind, exe, ["item.create", *args]))\n    rec = search(', "nomatch"),
    ("--related não grava", "create-search-gate.py",
     '        os.execvp(*_exec(kind, exe, ["item.create", *with_footer(args, footer)]))\n    if no_match:',
     '        os.execvp(*_exec(kind, exe, ["item.create", *args]))\n    if no_match:', "related"),
]


def main():
    fails, ok = [], 0
    for key, desc, fn in CASES:
        try:
            msg = fn()
        except Exception as exc:  # noqa: BLE001 — o caso que estoura é vermelho, nunca some
            msg = f"exceção {type(exc).__name__}: {exc}"
        if msg:
            fails.append(f"({key}) {desc}: {msg}")
        else:
            ok += 1
            print(f"ok   ({key}) {desc}")
    by_key = {k: fn for k, _, fn in CASES}
    clean = build_tree(os.path.join(SCRATCH, "clean"))
    targets = sorted({m[4] for m in MUTANTS})
    stub_cases = {"fails", "nosearch"}
    clean_bad = []
    for k in targets:
        try:
            msg = by_key[k](None if k in stub_cases else clean)
        except Exception as exc:  # noqa: BLE001
            msg = f"exceção {type(exc).__name__}: {exc}"
        if msg:
            clean_bad.append(f"({k}) {msg}")
    kills = 0
    if clean_bad:
        fails.append("cópia limpa NÃO ficou verde no arranjo dos mutantes — nenhum mutante conta: " + "; ".join(clean_bad))
    else:
        for name, fname, old, new, target in MUTANTS:
            dst = os.path.join(SCRATCH, "mut-" + name.replace(" ", "-").replace("/", "-"))
            mtm = build_tree(dst, stub=target in stub_cases)
            path = os.path.join(mtm, fname)
            with open(path, encoding="utf-8") as fh:
                src = fh.read()
            if src.count(old) != 1:
                fails.append(f"mutante «{name}»: a âncora não está no {fname} exatamente uma vez (a cura mudou?)")
                continue
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(old, new))
            try:
                msg = _stub_case(target, mtm) if target in stub_cases else by_key[target](mtm)
            except Exception as exc:  # noqa: BLE001 — caso que estoura no mutante é caso vermelho (morde)
                msg = f"exceção {type(exc).__name__}: {exc}"
            if msg:
                kills += 1
                print(f"ok   mutante «{name}» morde ({target})")
            else:
                fails.append(f"mutante «{name}» NÃO morde: o caso ({target}) ficou verde")
    shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print(f"FALHA ({len(fails)}):")
        for f in fails:
            print(f"- {f}")
    state = "vermelha" if clean_bad else "verde"
    print(f"task-manager-create-search-bench: {ok}/{len(CASES)} caso(s) verdes; {kills}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {state}")
    return 0 if not fails else 1


def _stub_case(target, mtm):
    """Os casos de stub montam a própria árvore; o mutante entra pela árvore mutada já com o stub."""
    w = World(mtm, stub="fail" if target == "fails" else "nosearch")
    if target == "fails":
        rc, _, err = w.run("item.create", "--title", "Zebra xilofone quântico")
        rc2, _, err2 = w.run("item.create", "--title", "Zebra xilofone quântico", "--no-match", "zebra")
        if rc != 2 or rc2 != 2 or "LACUNA" not in err or "LACUNA" not in err2 or w.stub_creates():
            return f"rc {rc}/{rc2}, criados {w.stub_creates()}"
        return ""
    return c_no_search_capability(mtm)


if __name__ == "__main__":
    sys.exit(main())
