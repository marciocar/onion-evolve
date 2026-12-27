#!/usr/bin/env python3
"""card-node.py — todo card do task manager tem nó no grafo (SAC-1244).

Por que existe: palavra do maestro em 2026-12-14, «temos que rumar para isso, todo card tem que ter grafo». Medido em
2026-12-16: 27 de 243 cards abertos apareciam em algum .kg.yaml, e nada cobrava o nó.

Onde mora o nó (D_CARD_NODE_LIVES_OUTSIDE_REPO_1216): FORA do repo, porque o repo é público e título de card pode trazer
nome de cliente, e porque um arquivo por criação sujaria a árvore e daria conflito entre sessões.
  ${XDG_STATE_HOME:-~/.local/state}/onion/card-nodes/<repo>-<hash do git common dir>/   (0700; TM_CARD_NODES_ROOT troca)
    store/<card>/card.kg.yaml    um armazém do kg_store por card (contrato v4, histórico, trava): custo plano por card
    ratchet.json · history.tsv   o menor número de abertos sem nó já medido, e cada medição gravada
O card local KG-<n> já É um grafo: as arestas entram nele, sem segundo nó. O `tm.sh sync` as leva ao nó do id remoto.

Forma: nó <ID com _> (artifact; título, status, trace = URL do card; x_card = {key, provider, created_at}) e, por vizinho,
um nó-referência REF_* com x_ref (o card ou `<arquivo>#<nó>`) e a aresta card → REF. O vizinho mora em outro grafo e o
contrato só aceita aresta entre nós do mesmo armazém. x_unresolved: true = a referência não foi achada.

Uso (o tm.sh e o create-search-gate.py chamam o `run`; o resto é de operação):
  run <provider> <py|sh> <exe> <verbo> [args]   item.create | hierarchy.subtask_create | status.transition | link.create. Na criação
        aceita --node <arquivo.kg.yaml#ID> (repetível; confere que existe). ANTES de criar confere referência e armazém:
        falhou, rc 1, nada criado. DEPOIS de criado, falha do nó sai rc 0 com aviso: rc 1 faria repetir e duplicar.
  ensure <ID> [--node R] [--related IDs]        cria o nó de um card que já existe, ou acrescenta arestas
  adopt <ID> --from KG-<n>                      o sync o chama: copia título, estado e arestas do card local
  measure [--json] [--record]                   abertos, com nó, com aresta para fora, divergentes, e a catraca
  reconcile [--apply]                           alinha o estado do nó ao do card (fechado por merge não passa pelo tm.sh)
  import-triage <tsv> [--apply]                 nós dos cards antigos, da triagem; sem --apply não grava nada

Exit: 0 ok · 1 recusado · 2 uso ou NÃO MEDI (leitura que falhou nunca vira zero).
Instalação sem a kg-ssot (porta, adotante): a criação segue com a lacuna declarada, sem nó.
"""
import contextlib
import datetime
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
FIXTURES = HERE.parent.parent / "validation" / "kg-fixture-paths.sh"
CREATE = ("item.create", "hierarchy.subtask_create")
LOCAL_RE = re.compile(r"^KG-(?:[a-z]{2,8}-)?[1-9][0-9]{0,8}$")   # KG-<n> ou KG-<origem>-<n> (KG-62)
CARD_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,60}$")
REF_RE = re.compile(r"^([A-Za-z0-9_./-]+)#([A-Za-z][A-Za-z0-9_]*)$")
NODE_TYPES = {"entity", "claim", "decision", "question", "evidence", "artifact", "state", "event", "rule", "invariant", "policy"}
CLOSED = {"completed": "done", "done": "done", "closed": "done", "canceled": "superseded"}
OPEN_TYPES = "triage,backlog,unstarted,started"
RETRIES = 20


class Fail(Exception):
    def __init__(self, msg, rc=1):
        super().__init__(msg)
        self.rc = rc


class NoVendor(Exception):
    pass


def say(msg):
    print(f"tm (nó do card): {msg}", file=sys.stderr)


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False, indent=2))


def sibling(path):
    spec = importlib.util.spec_from_file_location(path.stem.replace("-", "_"), path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


# ── armazém ──────────────────────────────────────────────────────────────────
def kg():
    """O adapters/kg.py com o kg_store e o PyYAML carregados; é dele o dump, o LOADER e o KG_TASKS_ROOT."""
    if not hasattr(kg, "mod"):
        tools, why = sibling(HERE / "quota-fallback.py").store_tools()      # a mesma procura da queda por cota
        if tools is None:
            raise NoVendor(f"esta instalação não tem o kg_store da kg-ssot: {why}")
        mod = sibling(HERE / "adapters" / "kg.py")
        try:
            mod.load_store()
        except SystemExit:
            raise Fail("o adapter kg não carregou; a linha acima diz o que falta")
        kg.mod = mod
    return kg.mod


def state_dir(*which):
    """A pasta de estado do repositório, pela regra do quota-fallback.py; caminho relativo na variável é recusado lá."""
    quota = sibling(HERE / "quota-fallback.py")
    try:
        return pathlib.Path(quota.root_dir(*which))
    except quota.Fail as exc:
        raise Fail(str(exc), exc.rc)


def nodes_root():
    return state_dir("card-nodes", "TM_CARD_NODES_ROOT")


class CardStores:
    """Um armazém do kg_store por card, em <root>/store/<card>/card.kg.yaml. O kg_store julga cada gravação contra todos
    os grafos do armazém: num só, criar um card custava mais a cada nó guardado. Tudo nasce 700/600 (título de card)."""

    def __init__(self, root):
        self.root = root / "store"

    def path(self, key):
        return self.root / key.lower() / "card.kg.yaml"

    def keys(self):
        return sorted(e.name for e in os.scandir(self.root) if e.is_dir()) if self.root.is_dir() else []

    def _of(self, key, init=False):
        return kg().kg_store.VersionedStore(str(self.root / key.lower()), init=init)

    def read(self, key):
        if not (self.root / key.lower()).is_dir():
            raise kg().kg_store.NotFound(key)
        return self._of(key).read("card.kg.yaml")

    def write(self, key, text, **kw):
        with private():
            return self._of(key, init=True).write("card.kg.yaml", text, **kw)


class LocalCards:
    """Os cards KG-<n>, no armazém único do adapters/kg.py, com a mesma forma de chamada."""

    def __init__(self, root):
        self.store = kg().kg_store.VersionedStore(str(root))
        self.root = pathlib.Path(root)

    def path(self, key):
        return self.root / self.name(key)

    @staticmethod
    def name(key):
        return f"cards/{key.lower()}.kg.yaml"

    def read(self, key):
        return self.store.read(self.name(key))

    def write(self, key, text, **kw):
        return self.store.write(self.name(key), text, **kw)


@contextlib.contextmanager
def private():
    old = os.umask(0o077)
    try:
        yield
    finally:
        os.umask(old)


def open_store(root):
    try:
        with private():
            (root / "store").mkdir(parents=True, exist_ok=True)
            os.chmod(root, 0o700)
            with tempfile.TemporaryFile(dir=root / "store"):
                pass
        kg()
        return CardStores(root)
    except OSError as exc:
        raise Fail(f"não abri o armazém dos nós em {root}: {exc}. Cura: dê escrita à pasta, ou aponte "
                   "TM_CARD_NODES_ROOT (absoluto, fora de worktree git)")


def local_store(provider):
    """O armazém onde os cards KG-<n> moram: o do provider kg, ou o da queda local por cota."""
    mod = kg()
    try:
        root = mod.root_path() if provider == "kg" else state_dir() / "store"
        return LocalCards(root)
    except (mod.TmError, mod.kg_store.StoreError) as exc:
        raise Fail(f"não abri o armazém dos cards locais: {exc}")


def node_id(key):
    if LOCAL_RE.match(key):
        return key.upper().replace("-", "_")   # o mesmo id do adapters/kg.py: KG-nb-3 → KG_NB_3 (KG-62)
    nid = re.sub(r"[^A-Za-z0-9]", "_", key)
    return nid if nid[0].isalpha() else f"CARD_{nid}"


def read(store, key):
    """(doc, sha) ou (None, None) quando o card não tem grafo. Grafo ilegível é Fail, nunca «sem nó»."""
    mod = kg()
    try:
        text = store.read(key)
    except mod.kg_store.NotFound:
        return None, None
    except mod.kg_store.StoreError as exc:
        raise Fail(f"o grafo de {key} está ilegível: {exc}")
    try:
        doc = mod.yaml.load(text, Loader=mod.LOADER)
        main_node(doc, key)
    except (mod.yaml.YAMLError, StopIteration, TypeError, KeyError, AttributeError):
        raise Fail(f"o grafo de {key} está ilegível: sem o nó {node_id(key)}")
    return doc, mod.kg_store.sha256(text)


def main_node(doc, key):
    return next(n for n in doc["nodes"] if n["id"] == node_id(key))


def new_doc(key, title, status, url=None, provider=None, node_type="artifact"):
    node = {"id": node_id(key), "node_type": node_type, "plane": "DEV", "status": status, "impact": 3, "confidence": 0.5,
            "label": title or key, "x_card": {"key": key, "provider": provider or "", "created_at": now()}}
    if url:
        node["trace"] = url
    board = f"{node['id']}_BOARD"
    return {"meta": {"schema_version": "1", "id": f"card-{key.lower()}", "title": f"Card {key}"},
            "nodes": [{"id": board, "node_type": "entity", "plane": "DEV", "status": "open", "impact": 3, "confidence": 0.5,
                       "label": "Quadro de tarefas (âncora do card)"}, node],
            "edges": [{"from": node["id"], "to": board, "edge_type": "TRACES_TO"}]}


def add_edges(doc, key, links):
    """links = [(ref, edge_type, rótulo, resolvida)]. Devolve quantas arestas novas entraram."""
    me, added = node_id(key), 0
    for ref, edge_type, label, resolved in links:
        if ref == key:
            continue
        rid = next((n["id"] for n in doc["nodes"] if n.get("x_ref") == ref), None)
        if rid is None:
            base = rid = "REF_" + re.sub(r"[^A-Za-z0-9]", "_", ref.rsplit("#", 1)[-1])
            taken, i = {n["id"] for n in doc["nodes"]}, 2
            while rid in taken:
                rid, i = f"{base}_{i}", i + 1
            doc["nodes"].append({"id": rid, "node_type": "entity", "plane": "DEV", "status": "open", "impact": 1,
                                 "confidence": 0.5, "label": ref, "x_ref": ref, **({} if resolved else {"x_unresolved": True})})
        edge = {"from": me, "to": rid, "edge_type": edge_type, "label": label}
        if edge not in doc["edges"]:
            doc["edges"].append(edge)
            added += 1
    return added


def save(store, key, change, birth=None):
    """Lê, aplica change(doc) e grava; relê no conflito. Sem grafo, parte de birth() ou devolve None."""
    mod = kg()
    for _ in range(RETRIES):
        doc, sha = read(store, key)
        born = doc is None
        if born:
            if birth is None:
                return None
            doc, sha = birth(), mod.kg_store.NEW
        if not change(doc) and not born:
            return doc
        try:
            res = store.write(key, mod.dump(doc), message=f"card-node {key}", expected_sha256=sha)
        except mod.kg_store.StoreError as exc:
            raise Fail(f"o armazém recusou o nó de {key}: {exc}")
        if res["written"]:
            return doc
        if res["reason"] != "conflict":
            codes = [c for r in (res.get("verdict") or {}).get("results", []) for c in r["summary"]["MUST"]]
            raise Fail(f"o armazém recusou o nó de {key} ({res['reason']}: {', '.join(codes) or res.get('error')})")
    raise Fail(f"{RETRIES} conflitos seguidos ao gravar o nó de {key}")


def set_status(doc, key, status):
    node = main_node(doc, key)
    if node["status"] == status:
        return False
    node["status"] = status
    return True


# ── referências ──────────────────────────────────────────────────────────────
def repo_root():
    r = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    if r.returncode != 0:
        raise Fail("o diretório de trabalho não é repo git: não há grafo onde achar o nó")
    return pathlib.Path(r.stdout.strip())


def graphs(root):
    r = subprocess.run(["git", "-C", str(root), "ls-files", "-z", "*.kg.yaml"], capture_output=True, text=True)
    if r.returncode != 0:
        raise Fail(f"git ls-files saiu rc {r.returncode}: os grafos do repo não foram lidos")
    return [p for p in r.stdout.split("\0") if p]


def graph_ids(path):
    """Os ids dos nós de um grafo. Sem PyYAML (instalação sem a kg-ssot), pela linha `- id:`."""
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        raise Fail(f"não li {path}: {exc}")
    try:
        mod = kg()
        doc = mod.yaml.load(text, Loader=mod.LOADER)
        return {str(n["id"]) for n in doc["nodes"]}
    except NoVendor:
        return set(re.findall(r"""^\s*-\s+id:\s*["']?([A-Za-z][A-Za-z0-9_]*)["']?\s*$""", text, re.M))
    except Exception:  # noqa: BLE001 — YAML quebrado ou sem nodes: não há nó a citar
        raise Fail(f"{path} não é um grafo legível (sem a lista nodes)")


def resolve(ref):
    """`<arquivo ou nome do grafo>#<ID>` → `<caminho do repo>#<ID>`; Fail com a cura quando não existe."""
    m = REF_RE.match(ref)
    if not m:
        raise Fail(f"referência de nó inválida: '{ref}' (forma <arquivo.kg.yaml>#<ID>)", 2)
    name, nid = m.groups()
    root = repo_root()
    name = name[2:] if name.startswith("./") else name
    hits = [p for p in graphs(root) if p == name or os.path.basename(p) in (name, f"{name}.kg.yaml")]
    if name in hits:
        hits = [name]
    if len(hits) != 1:
        raise Fail(f"o grafo '{name}' " + ("não está no git deste repo" if not hits else f"é ambíguo: {', '.join(hits[:4])}")
                   + ". Cura: passe o caminho a partir da raiz (bash .claude/validation/kg-corpus-grep.sh <termos> acha o nó)")
    if nid not in graph_ids(root / hits[0]):
        raise Fail(f"o nó {nid} não existe em {hits[0]}. Cura: confira o id, ou crie o card sem --node")
    return f"{hits[0]}#{nid}"


def split_ids(values):
    return [x for v in values for x in re.split(r"[,\s]+", v) if x]


def link_of(ref, edge_type="TRACES_TO", label="relacionado"):
    """Aresta de uma referência do --related: card vai como veio (não se confere no provider); nó de grafo se confere."""
    if "#" not in ref:
        return (ref, edge_type, label, bool(CARD_RE.match(ref)))
    try:
        return (resolve(ref), edge_type, label, True)
    except Fail as exc:
        say(f"aviso: {exc}; a referência fica marcada como não achada")
        return (ref, edge_type, label, False)


# ── criar e transicionar ─────────────────────────────────────────────────────
def pop_nodes(args):
    nodes, rest, i = [], [], 0
    while i < len(args):
        if args[i].startswith("--node="):
            raise Fail("use --node <arquivo#ID>, não --node=<valor>", 2)
        if args[i] == "--node":
            if i + 1 >= len(args) or not args[i + 1].strip() or args[i + 1].startswith("--"):
                raise Fail("--node exige valor (<arquivo.kg.yaml>#<ID>)", 2)
            nodes.append(args[i + 1])
            i += 2
        else:
            rest.append(args[i])
            i += 1
    return split_ids(nodes), rest


def preflight(provider, nodes, related=(), parent=None):
    """O que pode falhar, falha AQUI, antes de o card existir. Devolve (links, lacuna)."""
    links = [(resolve(n), "TRACES_TO", "nasce de", True) for n in nodes]
    links += [link_of(r) for r in related]
    if parent:
        links.append((parent, "TRACES_TO", "fatia de", True))
    try:
        if provider == "kg":
            kg()      # o nó é o próprio card; quem abre e recusa o armazém é o adapter
        else:
            open_store(nodes_root())
    except NoVendor as exc:
        say(f"lacuna declarada: {exc}; o card nasce sem nó")
        return links, str(exc)
    return links, None


def child(provider, kind, exe, args):
    fallback = HERE / "quota-fallback.py"
    if provider == "linear" and fallback.is_file():
        return ["python3", "-I", "-B", str(fallback), provider, kind, exe, *args]
    return (["python3", "-I", "-B", exe] if kind == "py" else ["bash", exe]) + args


def call(cmd):
    """Roda o executável com o stderr à vista e devolve (rc, stdout, objeto JSON ou None)."""
    sys.stdout.flush()
    sys.stderr.flush()
    r = subprocess.run(cmd, stdout=subprocess.PIPE, text=True)
    try:
        data = json.loads(r.stdout)
    except ValueError:
        data = None
    return r.returncode, r.stdout, data if isinstance(data, dict) else None


def facts(data):
    """(chave, título, tipo do estado, url) na forma do linear.py/kg.py ou na do clickup.py."""
    st = data.get("state") or data.get("status") or {}
    kind = st.get("type") if isinstance(st, dict) else None
    key = data.get("identifier") or data.get("custom_id") or data.get("id")
    return key, data.get("title") or data.get("name") or "", (kind or "").lower(), data.get("url")


def create(provider, kind, exe, verb, args, plan, after=None):
    """`after(data)` corre com o card já criado, antes de o JSON sair; o que devolve é o rc (SAC-1655: fechar o trocado)."""
    links, gap = plan
    after = after or (lambda _data: 0)
    rc, raw, data = call(child(provider, kind, exe, [verb, *args]))
    if rc != 0 or data is None:
        sys.stdout.write(raw)
        return after({}) if rc == 0 else (rc if rc > 0 else 1)
    key, title, state, url = facts(data)
    relate(provider, kind, exe, key, links, data)   # o --related vira relação estruturada, com ou sem o nó (KG-63)
    if gap:
        data["node"] = {"error": gap}
        rc = after(data)
        emit(data)
        return rc
    try:
        if not key or not CARD_RE.match(str(key)):
            raise Fail("o provider não devolveu o id do card criado")
        if LOCAL_RE.match(key):
            store = local_store(provider)
            doc = save(store, key, lambda d: add_edges(d, key, links))
            if doc is None:
                raise Fail(f"o card local {key} não está no armazém")
        else:
            store = open_store(nodes_root())
            doc = save(store, key, lambda d: add_edges(d, key, links),
                       birth=lambda: new_doc(key, title, CLOSED.get(state, "open"), url, provider))
        data["node"] = {"id": node_id(key), "graph": str(store.path(key)), "edges": len(outward(doc, key))}
    except (Fail, NoVendor, OSError) as exc:
        cure = f"card-node.py ensure {key}"
        data["node"] = {"error": str(exc), "cure": cure}
        say(f"o card {key} FOI criado, mas o nó não: {exc}. Não repita a criação; cura: {cure}")
    rc = after(data)
    emit(data)
    return rc


LINKING = ("kg", "linear")   # os providers com link.create no executável (KG-63)


def relate(provider, kind, exe, key, links, data):
    """O --related vira relação estruturada no card, além do texto no corpo e da aresta do nó (KG-63). Falha aqui não
    desfaz o card: avisa, com a cura."""
    refs = [ref for ref, _, label, _ in links if label == "relacionado" and "#" not in ref and ref != key]
    if provider not in LINKING or not refs or not key:
        return
    made = []
    for ref in refs:
        rc, _, out = call(child(provider, kind, exe, ["link.create", key, ref, "--type", "relates"]))
        if rc == 0 and out:
            made.append({"type": "relates", "identifier": ref})
        else:
            say(f"o card {key} nasceu sem a relação com {ref} (rc {rc}); cura: tm.sh link.create {key} {ref} --type relates")
    data["relations"] = made


def declare_now(key, state, given):
    """A sessão declara o card que pôs em andamento e o tira quando ele fecha ou volta à fila (SAC-1692). Falha só avisa."""
    path, session = HERE / "work_now.py", os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    if not session or not path.is_file():
        return
    until = time.monotonic() + 1.0      # o teto das duas escritas somadas: a trava de outro não segura o comando
    try:
        work = sibling(path)
        if state == "started":
            work.declare(session, key, "status.transition", until)
        elif state in CLOSED or state in OPEN_TYPES.split(","):
            work.clear(session, key, until)
        if given != key and LOCAL_RE.match(given):     # o KG-<n> que já subiu responde pelo id remoto
            work.clear(session, given, until)
    except Exception as exc:  # noqa: BLE001 — cortesia: o card já mudou, e nada aqui muda o rc nem a saída
        say(f"não gravei que {key} é o card desta sessão: {exc}")


def transition(provider, kind, exe, args):
    rc, raw, data = call(child(provider, kind, exe, ["status.transition", *args]))
    key, _, state, _ = facts(data) if data else (None, None, "", None)
    if rc == 0 and state and key and not LOCAL_RE.match(key):     # o card local fecha o próprio nó no kg.py
        want = CLOSED.get(state, "open")
        try:
            root = nodes_root()
            if (root / "store").is_dir():
                save(open_store(root), key, lambda d: set_status(d, key, want))
        except NoVendor:
            pass
        except (Fail, OSError) as exc:
            say(f"{key} mudou de estado, mas o nó não: {exc}. Cura: card-node.py reconcile --apply")
    with contextlib.suppress(OSError):      # quem lia fechou: o card já mudou, declara; na saída o Python refaz o flush e dá o rc 120
        sys.stdout.write(raw)
        sys.stdout.flush()      # a resposta sai antes da cortesia: nada na declaração a atrasa nem a perde
    if rc == 0 and state and key:
        declare_now(key, state, args[0])
    return rc if rc >= 0 else 1


def link(provider, kind, exe, args):
    """link.create: a dependência gravada (blocked_by, ou blocks do outro lado) vira aresta DEPENDS_ON no nó de quem
    depende (SAC-1692). A relação é a fonte; falha no nó só avisa, com a cura."""
    rc, raw, data = call(child(provider, kind, exe, ["link.create", *args]))
    a, b, how = (str((data or {}).get(k) or "") for k in ("from", "to", "type"))
    if rc == 0 and how in ("blocks", "blocked_by") and CARD_RE.match(a) and CARD_RE.match(b):
        key, other = (a, b) if how == "blocked_by" else (b, a)
        links = [link_of(other, "DEPENDS_ON", "depende-de")]
        try:
            local = bool(LOCAL_RE.match(key))
            store = local_store(provider) if local else open_store(nodes_root()) if (nodes_root() / "store").is_dir() else None
            if store is None or save(store, key, lambda d: add_edges(d, key, links)) is None:
                cure = f"card-node.py ensure {key}, e repita o link.create"
                say(f"{key} depende de {other}: a relação está gravada, e o card não tem nó para a aresta. Cura: {cure}")
        except NoVendor:
            pass
        except (Fail, OSError) as exc:
            say(f"{key} depende de {other}: a relação está gravada, e a aresta do nó não: {exc}")
    sys.stdout.write(raw)
    return rc if rc >= 0 else 1


def v_run(argv):
    if len(argv) < 4:
        raise Fail("uso interno: card-node.py run <provider> <py|sh> <executável> <verbo> [args]", 2)
    provider, kind, exe, verb, args = argv[0], argv[1], argv[2], argv[3], argv[4:]
    if verb == "status.transition":
        return transition(provider, kind, exe, args)
    if verb == "link.create":
        return link(provider, kind, exe, args)
    if verb not in CREATE:
        raise Fail(f"run não serve o verbo {verb}", 2)
    nodes, args = pop_nodes(args)
    parent = args[0] if verb == CREATE[1] and args and not args[0].startswith("--") else None
    return create(provider, kind, exe, verb, args, preflight(provider, nodes, parent=parent))


# ── medir ────────────────────────────────────────────────────────────────────
def tm(*args):
    exe = os.environ.get("TM_CARD_NODE_TM") or str(HERE / "tm.sh")
    try:
        r = subprocess.run(["bash", exe, *args], capture_output=True, text=True, timeout=120)
    except subprocess.TimeoutExpired:
        raise Fail(f"NÃO MEDI: tm.sh {args[0]} passou de 120 s", 2)
    if r.returncode != 0:
        raise Fail(f"NÃO MEDI: tm.sh {args[0]} saiu rc {r.returncode}: {r.stderr.strip()[:200]}", 2)
    try:
        return json.loads(r.stdout)
    except ValueError:
        raise Fail(f"NÃO MEDI: tm.sh {args[0]} não devolveu JSON", 2)


PROVIDERS = ("jira", "clickup", "asana", "linear", "zoho", "kg", "none")


def env_file():
    """O .env que o tm.sh usa (o resolve_env_file de lá): o da worktree, senão o da árvore principal. Sem isto, o
    env-check de uma worktree responde «worktree-sem-env» e os cards locais saíam da conta, calados."""
    if os.environ.get("TM_ENV_FILE"):
        return os.environ["TM_ENV_FILE"]

    def git(*a):
        r = subprocess.run(["git", *a], capture_output=True, text=True)
        return r.stdout.strip() if r.returncode == 0 else ""
    top = pathlib.Path(git("rev-parse", "--show-toplevel") or os.getcwd())
    common = git("rev-parse", "--path-format=absolute", "--git-common-dir")
    for cand in (top / ".env", *([pathlib.Path(common).parent / ".env"] if common else [])):
        if cand.is_file():
            return str(cand)
    return str(top / ".env")


def provider_name():
    """O provider ativo. Resposta fora da lista é NÃO MEDI, nunca um provider a menos. Defesa em profundidade: com o mesmo
    arquivo de ambiente o tm.sh também recusa, então a bancada não tem mutante que isole esta linha (medido em 2026-12-17)."""
    r = subprocess.run(["bash", str(HERE / "env-check.sh"), "--env", env_file(), "--provider"], capture_output=True, text=True)
    name = r.stdout.strip()
    if r.returncode != 0 or name not in PROVIDERS:
        raise Fail(f"NÃO MEDI: o provider não foi lido (env-check rc {r.returncode}: {name or r.stderr.strip()[:120]})", 2)
    return name


def open_cards(provider):
    """As chaves dos cards abertos: os do provider e os locais à espera do sync."""
    data = tm("item.list", "--state-type", OPEN_TYPES, "--limit", "5000")
    rows = data.get("issues") if isinstance(data, dict) else None
    if not isinstance(rows, list) or data.get("truncated") is not False:
        raise Fail("NÃO MEDI: a lista de cards abertos veio sem «issues» ou truncada", 2)
    keys = [c["identifier"] for c in rows]
    if provider == "linear":
        r = subprocess.run(["python3", "-I", "-B", str(HERE / "quota-fallback.py"), "linear", "py", "-", "local.pending"],
                           capture_output=True, text=True)
        if r.returncode != 0:
            raise Fail(f"NÃO MEDI: os cards locais pendentes não foram lidos: {r.stderr.strip()[:200]}", 2)
        keys += [c["identifier"] for c in json.loads(r.stdout)["issues"] if c["state"]["type"] in OPEN_TYPES.split(",")]
    return keys


def cited_in_repo(keys):
    """Dos cards dados, os citados em algum grafo de conhecimento do repo (a definição da linha de base de 2026-12-16)."""
    root = repo_root()
    r = subprocess.run(["bash", str(FIXTURES), "--filter-knowledge"], input="\n".join(graphs(root)) + "\n",
                       capture_output=True, text=True, cwd=root)
    if r.returncode != 0:
        raise Fail(f"NÃO MEDI: kg-fixture-paths.sh saiu rc {r.returncode}", 2)
    want, found = set(keys), set()
    token = re.compile(r"(?<![A-Za-z0-9-])[A-Z][A-Z0-9]*-[0-9]+(?![0-9])")
    for p in filter(None, r.stdout.split("\n")):
        try:
            found |= want & set(token.findall((root / p).read_text(encoding="utf-8")))
        except (OSError, UnicodeDecodeError) as exc:
            raise Fail(f"NÃO MEDI: não li o grafo {p}: {exc}", 2)
    return found


def outward(doc, key):
    """As arestas do card para fora dele: alvo com x_ref achada. A âncora do quadro não conta."""
    refs = {n["id"] for n in doc["nodes"] if n.get("x_ref") and not n.get("x_unresolved")}
    return [e for e in doc["edges"] if e.get("from") == node_id(key) and e.get("to") in refs]


def stored_nodes(store):
    """Os nós de card do armazém. Um grafo ilegível para a medição inteira: pular seria contar a menos, calado."""
    mod = kg()
    for key in store.keys():
        try:
            doc = mod.yaml.load(store.read(key), Loader=mod.LOADER)
            yield next(n for n in doc["nodes"] if "x_card" in n)
        except mod.kg_store.NotFound:
            continue      # a criação ao lado abriu a pasta e ainda não gravou
        except (mod.yaml.YAMLError, mod.kg_store.StoreError, StopIteration, TypeError, KeyError):
            raise Fail(f"NÃO MEDI: o grafo {key} está ilegível em {store.root}", 2)


def search(score, need):
    """[{id, state, title, hits}] dos nós de card cujo título, id ou vizinho casa os termos: a busca de antes de abrir.
    O YAML só se carrega no grafo cujo texto cru já casa; grafo ilegível é Fail, nunca «zero»."""
    mod, root, out = kg(), nodes_root(), []
    store = CardStores(root)
    for key in store.keys():
        try:
            text = store.path(key).read_text(encoding="utf-8")
            if score(text) < need:
                continue
            doc = mod.yaml.load(text, Loader=mod.LOADER)
            node = next(n for n in doc["nodes"] if "x_card" in n)
            refs = [n["x_ref"] for n in doc["nodes"] if n.get("x_ref") and not n.get("x_unresolved")]
            hits = score(" ".join([node["label"], *refs]))
            if hits >= need:
                out.append({"id": node["x_card"]["key"], "state": node["status"], "hits": hits,
                            "title": node["label"][:140] + (f" → {', '.join(refs[:4])}" if refs else "")})
        except FileNotFoundError:
            continue
        except (OSError, UnicodeDecodeError, mod.yaml.YAMLError, StopIteration, TypeError, KeyError) as exc:
            raise Fail(f"o nó de card {store.path(key)} está ilegível ({type(exc).__name__})")
    return sorted(out, key=lambda n: -n["hits"])


def measure():
    try:
        kg()
    except NoVendor as exc:
        raise Fail(f"NÃO MEDI: {exc}", 2)
    provider = provider_name()
    cards = open_cards(provider)
    cited = cited_in_repo(cards)
    root = nodes_root()
    remote = CardStores(root) if (root / "store").is_dir() else None
    local = local_store(provider) if any(LOCAL_RE.match(k) for k in cards) else None
    own, edged, diverged = set(), set(), []
    for key in cards:
        store = local if LOCAL_RE.match(key) else remote
        try:
            doc = read(store, key)[0] if store else None
        except Fail as exc:
            raise Fail(f"NÃO MEDI: {exc}", 2)
        if doc is None:
            continue
        own.add(key)
        if outward(doc, key):
            edged.add(key)
        if main_node(doc, key)["status"] in CLOSED.values():
            diverged.append({"card": key, "card_state": "open", "node_status": main_node(doc, key)["status"]})
    live = set(cards)
    for node in stored_nodes(remote) if remote else []:
        if node["x_card"]["key"] not in live and node["status"] not in CLOSED.values():
            diverged.append({"card": node["x_card"]["key"], "card_state": "not_open", "node_status": node["status"]})
    without = [k for k in cards if k not in own and k not in cited]
    return {"at": now(), "open": len(cards), "with_node": len(own | cited), "own_node": len(own),
            "cited": len(cited), "without_node": len(without), "own_with_outward_edge": len(edged),
            "diverged": len(diverged), "diverged_cards": diverged, "without_cards": without}


def ratchet(m, record):
    """O número sem nó só pode cair. Compara com o menor já gravado; --record grava a medição e baixa o piso."""
    path = nodes_root() / "ratchet.json"
    try:
        floor = json.loads(path.read_text(encoding="utf-8"))["min_without"]
    except FileNotFoundError:
        floor = None
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise Fail(f"NÃO MEDI a catraca: {path} ilegível ({exc})", 2)
    m["floor"], m["ratchet"] = floor, "first" if floor is None else "up" if m["without_node"] > floor else "ok"
    if not record:
        return
    open_store(path.parent)
    cols = ("at", "open", "with_node", "own_node", "cited", "without_node", "own_with_outward_edge", "diverged")
    hist = path.with_name("history.tsv")
    with private():
        with open(hist, "a", encoding="utf-8") as fh:
            if fh.tell() == 0:
                fh.write("\t".join(cols) + "\n")
            fh.write("\t".join(str(m[c]) for c in cols) + "\n")
        if floor is None or m["without_node"] < floor:
            tmp = path.with_suffix(".tmp")
            tmp.write_text(json.dumps({"min_without": m["without_node"], "at": m["at"]}), encoding="utf-8")
            os.replace(tmp, path)


def v_measure(argv):
    if not set(argv) <= {"--json", "--record"}:
        raise Fail("uso: card-node.py measure [--json] [--record]", 2)
    m = measure()
    ratchet(m, "--record" in argv)
    if "--json" in argv:
        emit(m)
        return 0
    tail = {"first": "catraca: 1ª medição", "ok": f"catraca ok (piso {m['floor']})",
            "up": f"CATRACA SUBIU: {m['without_node']} sem nó, piso {m['floor']}"}[m["ratchet"]]
    print(f"{m['open']} cards abertos: {m['own_node']} com nó próprio; {m['cited']} citados em grafo do repo; "
          f"{m['own_with_outward_edge']} com aresta para fora do card; {m['without_node']} sem nó (nem próprio, nem citado); "
          f"{m['diverged']} com estado divergente; {tail}")
    return 0


def v_reconcile(argv):
    if argv not in ([], ["--apply"]):
        raise Fail("uso: card-node.py reconcile [--apply]", 2)
    out, bad = [], 0
    for d in measure()["diverged_cards"]:
        key = d["card"]
        if LOCAL_RE.match(key):
            continue
        try:
            want = CLOSED.get(facts(tm("item.read", key, "--lean"))[2], "open")
            if argv and want != d["node_status"]:
                save(open_store(nodes_root()), key, lambda doc: set_status(doc, key, want))
            out.append({"card": key, "from": d["node_status"], "to": want})
        except Fail as exc:
            bad += 1
            say(f"{key} não foi alinhado: {exc}")
    emit({"applied": bool(argv), "nodes": out, "failed": bad})
    return 1 if bad else 0


# ── criar o nó de card que já existe ─────────────────────────────────────────
def v_ensure(argv):
    nodes, rest = pop_nodes(argv)
    related = []
    while "--related" in rest[:-1]:
        i = rest.index("--related")
        related += split_ids([rest[i + 1]])
        del rest[i:i + 2]
    if len(rest) != 1 or not CARD_RE.match(rest[0]):
        raise Fail("uso: card-node.py ensure <ID> [--node <arquivo#ID>] [--related <ids>]", 2)
    provider = provider_name()
    links, gap = preflight(provider, nodes, related)
    if gap:
        raise Fail(gap)
    key, title, state, url = facts(tm("item.read", rest[0], "--lean"))
    if LOCAL_RE.match(key):
        store = local_store(provider)
        doc = save(store, key, lambda d: add_edges(d, key, links))
        if doc is None:
            raise Fail(f"o card local {key} não está no armazém")
    else:
        store = open_store(nodes_root())
        doc = save(store, key, lambda d: add_edges(d, key, links) + set_status(d, key, CLOSED.get(state, "open")),
                   birth=lambda: new_doc(key, title, CLOSED.get(state, "open"), url, provider))
    emit({"card": key, "node": node_id(key), "edges": len(outward(doc, key))})
    return 0


def v_adopt(argv):
    if len(argv) != 3 or argv[1] != "--from" or not LOCAL_RE.match(argv[2]) or not CARD_RE.match(argv[0]):
        raise Fail("uso: card-node.py adopt <ID remoto> --from KG-<n>", 2)
    key, src = argv[0], argv[2]
    doc = read(local_store("linear"), src)[0]
    if doc is None:
        raise Fail(f"o card local {src} não está no armazém")
    node, by_id = main_node(doc, src), {n["id"]: n for n in doc["nodes"]}
    quota = sibling(HERE / "quota-fallback.py").Local()

    def sent(ref):      # o vizinho que também nasceu local e já subiu vale pelo id remoto
        return (quota.entry(ref) or {}).get("remote") or ref if LOCAL_RE.match(ref) else ref
    links = [(sent(by_id[e["to"]]["x_ref"]), e["edge_type"], e.get("label", ""), not by_id[e["to"]].get("x_unresolved"))
             for e in doc["edges"] if e["from"] == node["id"] and by_id[e["to"]].get("x_ref")]
    save(open_store(nodes_root()), key, lambda d: add_edges(d, key, links),
         birth=lambda: new_doc(key, node["label"], node["status"], None, "linear"))
    return 0


# ── importar a triagem ───────────────────────────────────────────────────────
RELATIONS = {"fatia-de": "TRACES_TO", "depende-de": "DEPENDS_ON", "duplica": "TRACES_TO", "responde-a": "TRACES_TO",
             "mae-de": "TRACES_TO", "mesma-classe": "TRACES_TO"}


def triage_links(home, text, tracked):
    """(links, quantas não achei) das colunas no_status e arestas. `home` = o grafo que a triagem diz que já existe."""
    links, lost = [], 0
    graph = None
    m = re.match(r"^EXISTE\s+([A-Za-z0-9_./-]+)(?:#([A-Za-z][A-Za-z0-9_]*))?(?:\s+\(([A-Za-z][A-Za-z0-9_]*))?", home)
    if m:
        path = m.group(1).rstrip("/")
        hits = [p for p in tracked if p == path or p == f"{path}/{os.path.basename(path)}.kg.yaml"]
        hits = hits or [p for p in tracked if os.path.dirname(p) == path]
        if len(hits) == 1:
            graph = hits[0]
            ids = [i for i in graph_ids(repo_root() / graph) if (m.group(2) or m.group(3)) and i.startswith(m.group(2) or m.group(3))]
            links.append((f"{graph}#{ids[0]}" if len(ids) == 1 else graph, "TRACES_TO", "nasce de", True))
        else:
            lost += 1
    for item in (x.strip() for x in text.split(";")):
        if item in ("", "sem", "-"):
            continue
        rel, _, target = item.partition(" ")
        if rel not in RELATIONS:
            lost += 1
            continue
        refs = []
        c = re.match(r"^([A-Z][A-Z0-9]*-)([0-9]+(?:(?:\.\.|,)[0-9]+)*)(?:\([a-z]+\))?$", target)
        if c and c.group(1) != "PR-":
            for part in c.group(2).split(","):
                lo, _, hi = part.partition("..")
                refs += [f"{c.group(1)}{n}" for n in range(int(lo), min(int(hi or lo), int(lo) + 50) + 1)]
        elif graph and re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", target) and target in graph_ids(repo_root() / graph):
            refs = [f"{graph}#{target}"]
        if not refs:
            lost += 1
        links += [(r, RELATIONS[rel], rel, True) for r in refs]
    return links, lost


def v_import(argv):
    apply = "--apply" in argv
    rest = [a for a in argv if a != "--apply"]
    if len(rest) != 1 or rest[0].startswith("--"):
        raise Fail("uso: card-node.py import-triage <tsv> [--apply]", 2)
    try:
        lines = pathlib.Path(rest[0]).read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError) as exc:
        raise Fail(f"não li a triagem: {type(exc).__name__}", 2)
    rows = [ln.split("\t") for ln in lines if ln.strip() and not (ln.startswith("#") and "\t" not in ln)]
    head = [h.strip().lstrip("# ") for h in rows[0]] if rows else []
    need = ("card", "estado", "no_status", "arestas", "conferir", "titulo")
    if not set(need) <= set(head):
        raise Fail(f"a triagem não tem as colunas {', '.join(need)}", 2)
    tracked, plan, skipped = graphs(repo_root()), [], 0
    for r in rows[1:]:
        row = dict(zip(head, r))
        if len(r) != len(head) or not re.fullmatch(r"[A-Z][A-Z0-9]*-[0-9]+", row["card"]) or LOCAL_RE.match(row["card"]):
            skipped += 1      # o conteúdo da linha nunca sai: pode trazer nome de cliente
            continue
        t = re.match(r"^CRIAR\s+([a-z]+)@", row["no_status"])
        links, lost = triage_links(row["no_status"], row["arestas"], tracked)
        plan.append({"card": row["card"], "node_type": t.group(1) if t and t.group(1) in NODE_TYPES else "artifact",
                     "status": CLOSED.get(row["estado"], "open"), "links": links, "edges_not_found": lost,
                     "check": row["conferir"].strip().upper() == "SIM", "title": row["titulo"]})
    kg()
    if apply and plan:
        store, provider = open_store(nodes_root()), provider_name()
        for p in plan:
            save(store, p["card"], lambda d, p=p: add_edges(d, p["card"], p["links"]),
                 birth=lambda p=p: new_doc(p["card"], p["title"], p["status"], None, provider, p["node_type"]))
    emit({"applied": apply, "cards": len(plan), "rows_skipped": skipped, "with_edge": sum(bool(p["links"]) for p in plan),
          "edges_not_found": sum(p["edges_not_found"] for p in plan),
          "plan": [{"card": p["card"], "node_type": p["node_type"], "status": p["status"], "check": p["check"],
                    "edges": [f"{label} {ref}" for ref, _, label, _ in p["links"]], "edges_not_found": p["edges_not_found"]}
                   for p in plan]})
    if not apply:
        say("dry-run: nada gravado; o maestro confere uma amostra antes do --apply")
    return 0


VERBS = {"run": v_run, "ensure": v_ensure, "adopt": v_adopt, "measure": v_measure, "reconcile": v_reconcile,
         "import-triage": v_import}


def main(argv):
    if not argv or argv[0] not in VERBS:
        raise Fail(f"uso: card-node.py <{' | '.join(VERBS)}> (o cabeçalho do arquivo diz cada um)", 2)
    return VERBS[argv[0]](argv[1:])


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (Fail, NoVendor) as exc:
        say(str(exc))
        sys.exit(getattr(exc, "rc", 1))
