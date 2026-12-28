#!/usr/bin/env -S python3 -I
"""adapters/kg.py — provider LOCAL `kg` do task manager: a FONTE das tarefas é o grafo (SAC-853).

Executa a decisão D_ONION_TRACKER_SOURCE_WINDOW_SPLIT_1205 (opção A: fonte no grafo, Linear como janela de mão
única). Sobe do spike SAC-837 e segue a topologia MEDIDA em docs/onion/graph/tm-kg-provider-2026-12.kg.yaml
(D_TM_KG_TOPOLOGIA_CARD_PARTITION_20261207): um armazém por instalação, UM GRAFO POR CARD.

O armazém é o kg_store da kg-ssot (vendor/kg-ssot/tools; no repo da própria kg-ssot, tools/), backend `versioned`: a cabeça em disco mais o
registro de eventos em `.kg-store/`. Toda gravação passa pelo contrato v4 (MUST) e pela trava do armazém (flock
exclusivo, um escritor por vez para todas as sessões) com o sha otimista por grafo, logo por card. Sem rede, sem chave.

Configuração: KG_TASKS_ROOT = caminho ABSOLUTO do armazém, fora de qualquer worktree git (o kg_store recusa disco e
versionado dentro de worktree). Lido do ambiente e, na falta, do .env COMO DADO pelo env-check.sh (`--get`), nunca
executado. Sem ele o adapter sai com rc 2: nunca cai num default dentro do repo.

Modelo do card (cunhagem do Onion, extensão x_* FORA do contrato v4; o perfil de tarefa no contrato é da kg-ssot):
  cards/kg-<n>.kg.yaml  · nó KG_<n> (node_type artifact; label = título; narrative = descrição) + âncora KG_<n>_BOARD
  x_task: {key, state, created_at, updated_at, priority, estimate?, project?, parent?, relations[]?, history[], comments[]}
  `status` do contrato deriva do estado: Done → done, Canceled → superseded, o resto → open.
  A mãe de uma subtarefa vai em x_task.parent (chave KG-<n>), nunca em aresta entre grafos.
  As relações (KG-63) vão em x_task.relations [{type, to, at}], pelo mesmo motivo: o vocabulário é o do Linear e do
  Jira (relates, blocks, blocked_by, duplicates), e o `to` é um card deste armazém ou um id de fora (SAC-12). O item.read
  devolve `relations` (as gravadas neste card) e `inverseRelations` (as que outros cards gravaram apontando para ele).

Concorrência:
  item.create, hierarchy.subtask_create, comment.add  relêem e tentam de novo no conflito (até KG_TASKS_RETRIES,
      default 20): não dependem do que o outro escreveu.
  status.transition, item.update, priority.set, estimate.points  NÃO tentam de novo: gravam com o sha lido (ou o --expected-sha256 do chamador); no
      conflito saem rc 1 com reason conflict e a cabeça atual, e quem chamou relê e decide.

Saída: JSON em stdout · erros em pt-BR em stderr · rc 0 ok, 1 recusado (conflito, contrato, não achado),
2 uso ou configuração.
"""
import datetime
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[3]
YAML_TEXT = HERE.parents[1] / "kg" / "yaml_text.py"   # irmão do task-manager no repo e no plugin, que não tem .claude/
# O armazém (kg_store da kg-ssot) e o PyYAML carregam TARDE, no main() e só para os verbos reais (SAC-1191): o
# --capabilities é a lista do executável, local e sem dependência, e a REGRA 104 o roda também no adotante e na porta
# sem a kg-ssot. Carregado no topo, o --capabilities saía rc 2 lá e a REGRA 104 reprovava.
kg_store = yaml = yaml_text = LOADER = None


def store_tools():
    """(pasta do kg_store, origem) ou (None, o que falta), pela regra única do utils/kg/kgssot_tools.py (SAC-1527)."""
    rule = REPO / ".claude" / "utils" / "kg" / "kgssot_tools.py"
    if rule.is_file():
        spec = importlib.util.spec_from_file_location("kgssot_tools", rule)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        if hasattr(mod, "store_tools"):
            return mod.store_tools(str(REPO))
    # cópia parcial, sem a regra (ou com a antiga) que prova o tools/ do repo: só o vendor vale
    vendor = REPO / "vendor" / "kg-ssot" / "tools"
    return (str(vendor), "vendor") if (vendor / "kg_store.py").is_file() else (None, f"não há kg_store.py em {vendor}")


def load_store():
    """Carrega kg_store e yaml nos globais; sem a kg-ssot ou sem PyYAML sai rc 2 (configuração)."""
    global kg_store, yaml, yaml_text, LOADER
    tools, why = store_tools()
    if tools is None:
        print(f"tm(kg): o provider kg exige o kg_store da kg-ssot: {why}. Vendorize a kg-ssot em "
              f"{REPO / 'vendor' / 'kg-ssot'} e repita. Se o vendor já existe, ele é parcial (o perfil gate não traz o kg_store.py): refaça com kg_vendor.py update --tag <tag> --profile full --source <clone ou URL da kg-ssot>, sem copiar o arquivo à mão", file=sys.stderr)
        sys.exit(2)
    sys.path.insert(0, str(YAML_TEXT.parent))
    sys.path.insert(0, tools)
    try:
        import kg_store as _kg_store
        import yaml as _yaml
        import yaml_text as _yaml_text
    except ImportError as exc:  # kg-ssot incompleta ou sem PyYAML: configuração, rc 2
        print(f"tm(kg): o provider kg exige a kg-ssot (procurei em {tools}), o PyYAML e o {YAML_TEXT}; "
              f"faltou: {exc.name or exc}", file=sys.stderr)
        sys.exit(2)
    kg_store, yaml, yaml_text = _kg_store, _yaml, _yaml_text
    LOADER = getattr(yaml, "CSafeLoader", yaml.SafeLoader)


CAPABILITIES = ["item.create", "item.read", "item.update", "item.list", "hierarchy.subtask_create",
                "hierarchy.subtask_list", "status.transition", "comment.add", "comment.list", "search.query",
                "project.list", "project.read", "assignee.set", "assignee.list", "watcher.add", "assignee.unassigned",
                "id.validate", "link.create", "priority.set", "estimate.points", "estimate.points_read"]
# o vocabulário de vínculo do interface.md (LinkType); o inverso de cada tipo, para a leitura do outro lado
LINK_TYPES = {"relates": "relates", "blocks": "blocked_by", "blocked_by": "blocks", "duplicates": "duplicated_by"}
FOREIGN_RE = re.compile(r"^[A-Z][A-Z0-9]{0,9}-[1-9][0-9]{0,8}$")   # a chave de time é maiúscula (SAC-12); sac-12 é erro de digitação
# estado → (type do vocabulário do Linear, que o pulso e o /engineer:cycle leem; status do contrato)
STATES = {"Backlog": ("backlog", "open"), "Todo": ("unstarted", "open"), "In Progress": ("started", "open"),
          "In Review": ("started", "open"), "Done": ("completed", "done"), "Canceled": ("canceled", "superseded")}
SHA_RE = re.compile(r"[0-9a-f]{64}")
NUM_RE = re.compile(r"[0-9]+(?:\.[0-9]+)?")
PRIORITIES = {"none": 0, "urgent": 1, "high": 2, "normal": 3, "medium": 3, "low": 4}   # os nomes do linear.py
POINTS_RE = re.compile(r"[0-9]{1,6}")   # inteiro de 0 a 999999, o mesmo teto do progress.sh
# KG-<n>, ou KG-<origem>-<n> no armazém do fallback de cota (KG-62): a origem é um rótulo curto da máquina (vps, nb),
# nunca endereço nem hostname, e entra só pelo KG_KEY_ORIGIN que o quota-fallback.py passa. O provider kg puro segue KG-<n>.
ORIGIN_RE = re.compile(r"^[a-z]{2,8}$")
KEY_RE = re.compile(r"^KG-(?:([a-z]{2,8})-)?([1-9][0-9]{0,8})$")
NAME_RE = re.compile(r"^cards/kg-(?:([a-z]{2,8})-)?([1-9][0-9]{0,8})\.kg\.yaml$")


class TmError(Exception):
    def __init__(self, msg, rc=1, extra=None):
        super().__init__(msg)
        self.rc, self.extra = rc, extra or {}


# ── armazém ──────────────────────────────────────────────────────────────────────────────────────────
def root_path():
    root = os.environ.get("KG_TASKS_ROOT", "").strip()
    env_file = os.environ.get("TM_ENV_FILE", "")
    if not root and env_file:
        r = subprocess.run(["bash", str(HERE.parent / "env-check.sh"), "--env", env_file, "--get", "KG_TASKS_ROOT"],
                           capture_output=True, text=True, timeout=15)
        root = r.stdout.strip() if r.returncode == 0 else ""
    if not root:
        raise TmError("KG_TASKS_ROOT ausente (nem no ambiente, nem no .env): diga o caminho ABSOLUTO do armazém de "
                      "tarefas, fora de worktree git — rode /meta:setup-integration", 2)
    if not os.path.isabs(root):
        raise TmError(f"KG_TASKS_ROOT precisa ser caminho absoluto (recebi '{root}')", 2)
    if ".git" in pathlib.PurePath(root).parts:
        raise TmError(f"KG_TASKS_ROOT não pode ficar dentro de uma pasta .git (recebi '{root}')", 2)
    return root


def store():
    root = root_path()
    # sem makedirs aqui: o init=True da kg-ssot 4.66 recusa raiz dentro de worktree ANTES de criar a pasta, e cria com
    # exist_ok (a corrida da criação, achada no spike SAC-837, foi curada na fonte no SAC-841)
    try:
        return kg_store.VersionedStore(root, init=True)
    except kg_store.StoreError as exc:
        raise TmError(f"armazém recusado em {root}: {exc}", 2)


def name_of(key):
    return f"cards/{key.lower()}.kg.yaml"


def check_key(key):
    if not isinstance(key, str) or not KEY_RE.fullmatch(key):
        raise TmError(f"id de card inválido: '{key}' (forma KG-<n> ou KG-<origem>-<n>)", 2)
    return key


def key_num(key):
    """O número do card, nas duas formas: a ordem de nascimento é uma só por armazém."""
    return int(KEY_RE.fullmatch(key).group(2))


def node_id(key):
    """KG-3 → KG_3; KG-nb-3 → KG_NB_3 (id de nó em maiúsculas)."""
    return key.upper().replace("-", "_")


def origin():
    """O rótulo de origem pedido pelo quota-fallback (KG_KEY_ORIGIN), ou '' sem ele."""
    o = os.environ.get("KG_KEY_ORIGIN", "").strip()
    if o and not ORIGIN_RE.fullmatch(o):
        raise TmError(f"KG_KEY_ORIGIN inválido: '{o}' (2 a 8 letras minúsculas, como vps ou nb)", 2)
    return o


def hold():
    """Costura da bancada (task-manager-kg-bench.py): KG_TASKS_HOLD_S segura a escrita entre a leitura e a gravação,
    para que dois processos se sobreponham de forma determinística. Teto de 10 s; vazio ou 0 = sem pausa."""
    raw = os.environ.get("KG_TASKS_HOLD_S", "").strip()
    if raw:
        try:
            secs = min(10.0, max(0.0, float(raw)))
        except ValueError:
            raise TmError("KG_TASKS_HOLD_S precisa ser número de segundos", 2)
        time.sleep(secs)


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def load(st, key):
    """(doc, sha) do grafo do card; NotFound vira rc 1."""
    try:
        text = st.read(name_of(key))
    except kg_store.NotFound:
        raise TmError(f"card não encontrado: {key}")
    try:
        return yaml.load(text, Loader=LOADER), kg_store.sha256(text)
    except yaml.YAMLError as exc:
        raise TmError(f"o grafo de {key} está ilegível no armazém: {str(exc).splitlines()[0]}")


def card_node(doc, key):
    nid = node_id(key)
    nodes = doc.get("nodes") if isinstance(doc, dict) else None
    if not isinstance(nodes, list):  # vazio, texto solto, lista na raiz: YAML válido com a forma errada
        raise TmError(f"o grafo de {key} está ilegível no armazém: sem a lista nodes")
    node = next((n for n in nodes if isinstance(n, dict) and n.get("id") == nid and isinstance(n.get("x_task"), dict)),
                None)
    if node is None:
        raise TmError(f"o grafo de {key} não tem o nó {nid} com x_task")
    return node


def dump(doc):
    # o título, o comentário ou o projeto com forma de número volta texto no leitor do contrato (KG-3)
    return yaml.dump(doc, Dumper=yaml_text.TextSafeDumper, allow_unicode=True, sort_keys=False, width=1000)


def all_cards(st):
    """[(key, node)] de todos os cards do armazém, lidos sem trava (leitura da cabeça)."""
    out = []
    for name in st.list():
        m = NAME_RE.match(name)
        if not m:
            continue
        key = f"KG-{m.group(1)}-{m.group(2)}" if m.group(1) else f"KG-{m.group(2)}"
        try:
            doc = yaml.load(st.read(name), Loader=LOADER)
            out.append((key, card_node(doc, key)))
        except (kg_store.StoreError, TmError, yaml.YAMLError) as exc:
            print(f"tm(kg): aviso: {name} ilegível, fora da leitura: {exc}", file=sys.stderr)
    return out


def write(st, key, doc, message, expected):
    res = st.write(name_of(key), dump(doc), message=message, expected_sha256=expected)
    if res["written"]:
        return res
    extra = {"reason": res["reason"], "head_sha256": res["sha256"]}
    if res.get("verdict") and res["reason"] == "gate":
        extra["verdict"] = [r for r in res["verdict"]["results"] if r["verdict"] == "FAIL"]
    if res.get("error"):
        extra["error"] = res["error"]
    raise TmError(f"{message}: armazém recusou ({res['reason']}); nada gravado", 1, extra)


# ── visão (a mesma forma do item.read/item.list do linear.py, nos campos que os consumidores leem) ──────
def sub_state(name):
    """O estado de um card como o view() o diz; sem `state:` no disco, None (nunca KeyError no item.read, no
    item.list nem na mãe)."""
    return {"name": name, "type": STATES.get(name, ("backlog", "open"))[0]} if name else None


def view(key, node, full=False, with_description=True):
    xt = node["x_task"]
    out = {"id": key, "identifier": key, "title": node.get("label", ""), "url": None,
           "priority": xt.get("priority", 0), "estimate": xt.get("estimate"),
           "createdAt": xt.get("created_at"), "updatedAt": xt.get("updated_at"),
           "dueDate": None, "archivedAt": None,
           "state": sub_state(xt.get("state")),  # card sem `state:` no disco: state nulo, nunca KeyError (KG-6)
           "team": {"key": "KG"}, "project": {"name": xt["project"]} if xt.get("project") else None,
           "parent": {"identifier": xt["parent"]} if xt.get("parent") else None, "labels": {"nodes": []},
           "relations": [{"type": r.get("type"), "identifier": r.get("to")} for r in xt.get("relations") or []
                         if isinstance(r, dict)],
           "assignee": {"id": xt["assignee"], "name": xt["assignee"]} if xt.get("assignee") else None,
           "requester": xt.get("requester"), "watchers": list(xt.get("watchers") or [])}
    if with_description:
        out["description"] = node.get("narrative", "")
    if full:
        out["comments"] = [{"id": f"{key}#c{i + 1}", "body": c.get("body", ""), "createdAt": c.get("at"),
                            "user": {"name": c.get("by")} if c.get("by") else None}
                           for i, c in enumerate(xt.get("comments", []))]
        out["activity"] = [{"createdAt": h.get("at"), "actor": h.get("by"),
                            "changes": [{"field": "state", "from": h.get("from"), "to": h.get("to")}]}
                           for h in xt.get("history", []) if h.get("from") is not None]
        out["source"] = {"provider": "kg", "graph": name_of(key), "node": node_id(key)}
    return out


# ── argumentos (molde do linear.py: --opção valor e posicionais) ──────────────────────────────────────
def opts(args, names, flags=()):
    for a in args:  # argv não UTF-8 chega com surrogate (surrogateescape) e gravaria um card que ninguém relê
        try:
            a.encode("utf-8")
        except UnicodeEncodeError:
            raise TmError("argumento não é texto UTF-8: nada gravado", 2)
    o, pos, i = {}, [], 0
    while i < len(args):
        a = args[i]
        if a == "--":  # o resto é posicional, mesmo começando com -- (um comentário «--negrito»)
            pos.extend(args[i + 1:])
            break
        if a.startswith("--"):
            k = a[2:].replace("-", "_")
            if k in flags:
                o[k] = True
                i += 1
                continue
            if k not in names:
                raise TmError(f"opção desconhecida: {a}", 2)
            if i + 1 >= len(args) or (args[i + 1].startswith("--") and args[i + 1] != "--"):
                raise TmError(f"{a} exige valor (texto que começa com -- vai depois de um -- isolado)", 2)
            o[k] = args[i + 1]
            i += 2
        else:
            pos.append(a)
            i += 1
    return o, pos


def need(pos, n, usage):
    if len(pos) != n:
        raise TmError(f"uso: tm.sh {usage}", 2)


def body_of(o, pos, usage):
    if "body_file" in o:
        try:
            return pathlib.Path(o["body_file"]).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            raise TmError(f"não li {o['body_file']} como texto UTF-8: {exc}", 2)
    return pos[1]


def retries():
    try:
        return max(1, int(os.environ.get("KG_TASKS_RETRIES", "20")))
    except ValueError:
        raise TmError("KG_TASKS_RETRIES precisa ser inteiro", 2)


# ── verbos ───────────────────────────────────────────────────────────────────────────────────────────
def create(o):
    title = (o.get("title") or "").strip()
    if not title:
        raise TmError("item.create exige --title", 2)
    state = state_name(o.get("state", "Backlog"))
    try:
        prio = int(o.get("priority", "0"))
    except ValueError:
        prio = -1
    if not 0 <= prio <= 4:
        raise TmError("--priority precisa ser inteiro de 0 a 4 (0 sem, 1 urgente … 4 baixa)", 2)
    st = store()
    parent = o.get("parent")
    if parent is not None:
        check_key(parent)
        load(st, parent)  # a mãe precisa existir
    for attempt in range(1, retries() + 1):
        nums = [int(m.group(2)) for n in st.list() if (m := NAME_RE.match(n))]
        tag = origin()
        key = f"KG-{tag}-{max(nums, default=0) + 1}" if tag else f"KG-{max(nums, default=0) + 1}"
        nid, ts = node_id(key), now()
        node = {"id": nid, "node_type": "artifact", "plane": "DEV", "status": STATES[state][1], "impact": 3,
                "confidence": 0.5, "label": title}
        if o.get("description"):
            node["narrative"] = o["description"]
        xt = {"key": key, "state": state, "created_at": ts, "updated_at": ts, "priority": prio}
        if o.get("project"):
            xt["project"] = o["project"]
        if parent:
            xt["parent"] = parent
        if o.get("assignee"):
            xt["assignee"] = o["assignee"]
        if o.get("requester"):
            xt["requester"] = o["requester"]
            xt["watchers"] = [o["requester"]]
        xt["history"] = [{"to": state, "at": ts}]
        xt["comments"] = []
        node["x_task"] = xt
        hold()
        doc = {"meta": {"schema_version": "1", "id": f"card-{key.lower()}", "title": f"Card {key}"},
               "nodes": [{"id": f"{nid}_BOARD", "node_type": "entity", "plane": "DEV", "status": "open",
                          "impact": 3, "confidence": 0.5, "label": "Quadro de tarefas (âncora do card)"}, node],
               "edges": [{"from": nid, "to": f"{nid}_BOARD", "edge_type": "TRACES_TO"}]}
        res = st.write(name_of(key), dump(doc), message=f"tm item.create {key}", expected_sha256=kg_store.NEW)
        if res["written"]:
            return {**view(key, node), "graph": name_of(key), "sha256": res["sha256"], "ref": res["ref"],
                    "attempts": attempt}
        if res["reason"] != "conflict":
            write(st, key, doc, f"tm item.create {key}", kg_store.NEW)  # levanta com o veredito
    raise TmError(f"item.create: {retries()} conflitos seguidos, desisti (nada gravado)")


def v_item_create(args):
    o, pos = opts(args, ["title", "description", "parent", "state", "priority", "project", "assignee", "requester"])
    if pos:
        raise TmError("uso: tm.sh item.create --title T [--description D] [--parent KG-n] [--state S] "
                      "[--priority 0-4] [--project P] [--assignee PESSOA] [--requester PESSOA]", 2)
    for k in ("assignee", "requester"):
        if k in o:
            o[k] = person(o[k])
    assignee_guard(o)
    out = create(o)
    if o.get("requester"):
        out["requester"] = o["requester"]
        out["watcher_applied"] = True
    return out


def v_subtask_create(args):
    o, pos = opts(args, ["title", "description", "state", "priority", "project"])
    need(pos, 1, "hierarchy.subtask_create <KG-n mãe> --title T [--description D]")
    return create({**o, "parent": pos[0]})


def v_item_read(args):
    o, pos = opts(args, [], flags=("lean",))
    need(pos, 1, "item.read <KG-n> [--lean]")
    key = check_key(pos[0])
    st = store()
    doc, sha = load(st, key)
    node = card_node(doc, key)
    out = view(key, node, full=not o.get("lean"))
    out["sha256"] = sha
    if not o.get("lean"):
        # title e state como no linear.py: o engineer-cycle.sh (etapa work) lê daqui se a subtarefa está Done (KG-6).
        # Subtarefa sem `state:` no disco entra com state nulo: uma filha torta não derruba a leitura da mãe.
        subs = [(k, n) for k, n in all_cards(st) if n["x_task"].get("parent") == key]
        out["hierarchy"] = {"parent": node["x_task"].get("parent"), "subtasks": [
            {"identifier": k, "title": n.get("label", ""), "state": sub_state(n["x_task"].get("state")),
             "estimate": n["x_task"].get("estimate")}
            for k, n in sorted(subs, key=lambda kn: key_num(kn[0]))]}
        rows = all_cards(st)
        whole = len(rows) == sum(1 for n in st.list() if NAME_RE.match(n))      # card ilegível pode ter a relação
        # o outro lado de cada relação: quem gravou «KG-2 blocks KG-5» faz o KG-5 ler «blocked_by KG-2»
        out["inverseRelations"] = [{"type": LINK_TYPES.get(r.get("type"), r.get("type")), "identifier": k}
                                   for k, n in sorted(rows, key=lambda kn: key_num(kn[0])) if k != key
                                   for r in n["x_task"].get("relations") or [] if isinstance(r, dict) and r.get("to") == key]
        # a mesma forma do linear.py (SAC-1692); recorded false é «ninguém registrou», e null é «não li tudo»
        both = out["relations"] + out["inverseRelations"]
        on, by = (list(dict.fromkeys(r["identifier"] for r in both if r["type"] == t)) for t in ("blocked_by", "blocks"))
        out["dependencies"] = {"depends_on": on, "needed_by": by, "recorded": True if on or by else False if whole else None}
    return out


def v_link_create(args):
    """link.create <de> <para> [--type relates|blocks|blocked_by|duplicates]: grava a relação no card <de>.
    Idempotente: a mesma relação já gravada sai rc 0 com created false, sem segunda entrada."""
    o, pos = opts(args, ["type"])
    usage = "link.create <KG-n> <KG-n|ID de fora> [--type relates|blocks|blocked_by|duplicates]"
    need(pos, 2, usage)
    if len(pos) != 2:
        raise TmError(f"uso: tm.sh {usage}", 2)
    src, dst, kind = check_key(pos[0]), pos[1], o.get("type", "relates")
    if kind not in LINK_TYPES:
        raise TmError(f"--type '{kind}' sem equivalente: use {', '.join(LINK_TYPES)} (tipo sem equivalente é erro, não aproximação)", 2)
    if dst == src:
        raise TmError(f"{src} não se relaciona consigo mesmo", 2)
    back = False
    if KEY_RE.fullmatch(dst):
        node = card_node(load(store(), dst)[0], dst)    # o card de destino deste armazém precisa existir
        # «relates» é simétrica: B relates A já gravada vale como A relates B, sem segunda entrada
        back = kind == "relates" and any(isinstance(r, dict) and r.get("type") == "relates" and r.get("to") == src
                                         for r in node["x_task"].get("relations") or [])
    elif not FOREIGN_RE.fullmatch(dst):
        raise TmError(f"destino inválido: '{dst}' (um KG-<n> deste armazém ou um id de fora como SAC-12)", 2)
    made = {}

    def change(node, ts):
        rels = node["x_task"].setdefault("relations", [])
        made["created"] = not back and not any(isinstance(r, dict) and r.get("type") == kind and r.get("to") == dst for r in rels)
        if made["created"]:
            rels.append({"type": kind, "to": dst, "at": ts})
        return None if made["created"] else UNCHANGED   # sem a forma literal do transition: a âncora do mutante de lá é 1×

    mutate(src, change, f"tm link.create {src} {kind} {dst}", retry=True)
    return {"from": src, "to": dst, "type": kind, "created": made["created"]}


def mutate(key, change, message, expected=None, retry=False):
    """Lê, aplica change(node, ts) e grava. retry: relê e reaplica no conflito (só quem não depende do lido)."""
    check_key(key)
    if expected is not None and not SHA_RE.fullmatch(expected):
        raise TmError("--expected-sha256 precisa ser sha256 em hexa (64 caracteres)", 2)
    st = store()
    for _ in range(retries() if retry else 1):
        doc, sha = load(st, key)
        node = card_node(doc, key)
        ts = now()
        info = change(node, ts)
        if info is UNCHANGED:
            if expected and expected != sha:
                raise TmError(f"{message}: sha do chamador não é o da cabeça; nada gravado", 1,
                              {"reason": "conflict", "head_sha256": sha})
            return {**view(key, node), "unchanged": True, "sha256": sha}
        hold()
        node["x_task"]["updated_at"] = ts
        try:
            res = write(st, key, doc, message, expected or sha)
        except TmError as exc:
            if retry and exc.extra.get("reason") == "conflict" and not expected:
                continue
            raise
        return {**view(key, node), **(info or {}), "sha256": res["sha256"], "ref": res["ref"]}
    raise TmError(f"{message}: {retries()} conflitos seguidos, desisti (nada gravado)")


UNCHANGED = object()


def state_name(raw):
    """O nome canônico do estado, sem diferenciar caixa; desconhecido é rc 2."""
    low = {s.lower(): s for s in STATES}
    if raw.lower() not in low:
        raise TmError(f"estado desconhecido '{raw}' (conhecidos: {', '.join(STATES)})", 2)
    return low[raw.lower()]


def v_status_transition(args):
    o, pos = opts(args, ["expected_sha256", "by"])
    need(pos, 2, "status.transition <KG-n> <estado> [--expected-sha256 SHA] [--by quem]")
    key, state = pos[0], state_name(pos[1])

    def change(node, ts):
        xt = node["x_task"]
        prev = xt["state"]
        if prev == state:  # transição para o mesmo estado: nada a gravar, sem entrada falsa no histórico
            return UNCHANGED
        xt["state"] = state
        xt["history"].append({"from": prev, "to": state, "at": ts, **({"by": o["by"]} if o.get("by") else {})})
        node["status"] = STATES[state][1]
        return {"from": prev, "to": state}
    return mutate(key, change, f"tm status.transition {key} -> {state}", expected=o.get("expected_sha256"))


def v_item_update(args):
    o, pos = opts(args, ["title", "description", "expected_sha256"])
    need(pos, 1, "item.update <KG-n> [--title T] [--description D] [--expected-sha256 SHA]")
    if "title" not in o and "description" not in o:
        raise TmError("item.update sem campo: passe --title e/ou --description", 2)
    if "title" in o and not o["title"].strip():
        raise TmError("--title não pode ser vazio", 2)

    def change(node, ts):
        if "title" in o:
            node["label"] = o["title"]
        if "description" in o:
            if o["description"]:
                node["narrative"] = o["description"]
            else:
                node.pop("narrative", None)
    return mutate(pos[0], change, f"tm item.update {pos[0]}", expected=o.get("expected_sha256"))


def v_priority_set(args):
    """A prioridade em x_task.priority, com a mesma linha de comando do linear.py (SAC-1723)."""
    o, pos = opts(args, ["expected_sha256"])
    need(pos, 2, "priority.set <KG-n> <0-4|none|urgent|high|normal|low> [--expected-sha256 SHA]")
    raw = pos[1].lower()
    if raw not in PRIORITIES and raw not in ("0", "1", "2", "3", "4"):
        raise TmError(f"prioridade inválida: '{pos[1]}' (0-4 ou none|urgent|high|normal|low); nada gravado", 2)
    want = PRIORITIES[raw] if raw in PRIORITIES else int(raw)

    def change(node, ts):
        if node["x_task"].get("priority", 0) == want:
            return UNCHANGED
        node["x_task"]["priority"] = want
    return mutate(pos[0], change, f"tm priority.set {pos[0]} -> {want}", expected=o.get("expected_sha256"))


def v_estimate_points(args):
    """Story points em x_task.estimate. A mesma linha de comando do linear.py; o armazém não tem escala de time."""
    o, pos = opts(args, ["expected_sha256"], flags=("clear",))
    if len(pos) != (1 if o.get("clear") else 2):
        raise TmError("uso: tm.sh estimate.points <KG-n> <pontos> | estimate.points <KG-n> --clear", 2)
    if not o.get("clear") and not POINTS_RE.fullmatch(pos[1]):
        raise TmError(f"pontos têm de ser inteiro de 0 a 999999: '{pos[1]}'; nada gravado", 2)
    points = None if o.get("clear") else int(pos[1])
    seen = {}

    def change(node, ts):
        xt = node["x_task"]
        seen["previous"] = xt.get("estimate")
        if points is None:
            xt.pop("estimate", None)
        else:
            xt["estimate"] = points
        return UNCHANGED if seen["previous"] == points else None   # mesmo valor: nada a gravar
    out = mutate(pos[0], change, f"tm estimate.points {pos[0]}", expected=o.get("expected_sha256"))
    return {"issue": pos[0], "estimate": out["estimate"], "previous": seen["previous"], "scale": None, "sha256": out["sha256"]}


def v_estimate_points_read(args):
    _, pos = opts(args, [])
    need(pos, 1, "estimate.points_read <KG-n>")
    key = check_key(pos[0])
    return {"issue": key, "estimate": card_node(load(store(), key)[0], key)["x_task"].get("estimate"), "scale": None}


def v_comment_add(args):
    o, pos = opts(args, ["body_file", "by"])
    usage = "comment.add <KG-n> \"texto\" | comment.add <KG-n> --body-file <arquivo>"
    if len(pos) != (1 if "body_file" in o else 2):
        raise TmError(f"uso: tm.sh {usage}", 2)
    body = body_of(o, pos, usage)
    if not body.strip():
        raise TmError("comentário vazio", 2)

    def change(node, ts):
        cs = node["x_task"].setdefault("comments", [])
        cs.append({"at": ts, "body": body, **({"by": o["by"]} if o.get("by") else {})})
        return {"comment": {"id": f"{pos[0]}#c{len(cs)}", "createdAt": ts}}
    return mutate(pos[0], change, f"tm comment.add {pos[0]}", retry=True)


def v_comment_list(args):
    _, pos = opts(args, [])
    need(pos, 1, "comment.list <KG-n>")
    key = check_key(pos[0])
    doc, _ = load(store(), key)
    cs = view(key, card_node(doc, key), full=True)["comments"]
    return {"issue": key, "count": len(cs), "truncated": False, "comments": cs}


def v_item_list(args):
    o, pos = opts(args, ["state", "state_type", "older_than_days", "team", "project", "limit"],
                  flags=("include_archived", "with_description"))
    if pos:
        raise TmError("uso: tm.sh item.list [--state N] [--state-type a,b] [--older-than-days N] [--project P] "
                      "[--with-description] [--limit N]", 2)
    try:
        limit = int(o.get("limit", "250"))
        if "older_than_days" in o and not NUM_RE.fullmatch(o["older_than_days"]):
            raise ValueError(o["older_than_days"])
        days = float(o["older_than_days"]) if "older_than_days" in o else None
    except ValueError:
        raise TmError("--limit e --older-than-days precisam ser números", 2)
    if days is not None and not 0 <= days <= 36500:
        raise TmError("--older-than-days precisa ser número de 0 a 36500", 2)
    if limit < 1:
        raise TmError("--limit precisa ser ≥ 1", 2)
    if o.get("team") and o["team"].upper() != "KG":
        return {"count": 0, "truncated": False, "include_archived": bool(o.get("include_archived")),
                "updated_before": None, "filter": {"team": o["team"]}, "issues": []}
    types = {t.strip().lower() for t in o["state_type"].split(",")} if o.get("state_type") else None
    known = {t for t, _ in STATES.values()} | {"triage"}
    if types and not types <= known:
        raise TmError(f"--state-type desconhecido: {', '.join(sorted(types - known))} (conhecidos: {', '.join(sorted(known))})", 2)
    before = None
    if days is not None:
        before = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=days)).strftime(
            "%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"
    rows = []
    for key, node in sorted(all_cards(store()), key=lambda kn: -key_num(kn[0])):
        v = view(key, node, with_description=bool(o.get("with_description")))
        if o.get("state") and (v["state"] or {}).get("name", "").lower() != o["state"].lower():
            continue
        if types and (v["state"] or {}).get("type") not in types:
            continue
        if o.get("project") and (v["project"] or {}).get("name") != o["project"]:
            continue
        if before and (v["updatedAt"] or "") >= before:
            continue
        rows.append(v)
    return {"count": min(len(rows), limit), "truncated": len(rows) > limit,
            "include_archived": bool(o.get("include_archived")), "updated_before": before,
            "filter": {k: v for k, v in o.items() if k in ("state", "state_type", "project")},
            "issues": rows[:limit]}


def v_subtask_list(args):
    _, pos = opts(args, [])
    need(pos, 1, "hierarchy.subtask_list <KG-n>")
    key = check_key(pos[0])
    st = store()
    load(st, key)
    kids = [view(k, n, with_description=False) for k, n in sorted(all_cards(st), key=lambda kn: key_num(kn[0]))
            if n["x_task"].get("parent") == key]
    return {"parent": key, "count": len(kids), "subtasks": kids}


def v_search_query(args):
    o, pos = opts(args, ["limit"])
    need(pos, 1, "search.query \"<texto>\" [--limit N]")
    q = pos[0].lower()
    try:
        limit = int(o.get("limit", "50"))
    except ValueError:
        raise TmError("--limit precisa ser inteiro", 2)
    if limit < 1:
        raise TmError("--limit precisa ser ≥ 1", 2)
    hits = [view(k, n, with_description=False) for k, n in sorted(all_cards(store()), key=lambda kn: -key_num(kn[0]))
            if q in (n.get("label", "") + "\n" + n.get("narrative", "")).lower()]
    return {"query": pos[0], "count": len(hits[:limit]), "issues": hits[:limit]}


def v_project_list(args):
    _, pos = opts(args, [])
    need(pos, 0, "project.list")
    names = sorted({n["x_task"]["project"] for _, n in all_cards(store()) if n["x_task"].get("project")})
    return [{"id": p, "name": p} for p in names]


def v_project_read(args):
    _, pos = opts(args, [])
    need(pos, 1, "project.read <nome>")
    cards = [n for _, n in all_cards(store()) if n["x_task"].get("project") == pos[0]]
    if not cards:
        raise TmError(f"projeto não encontrado: {pos[0]}")
    by = {}
    for n in cards:
        by[n["x_task"]["state"]] = by.get(n["x_task"]["state"], 0) + 1
    return {"id": pos[0], "name": pos[0], "cards": len(cards), "by_state": by}


def v_id_validate(args):
    _, pos = opts(args, [])
    need(pos, 1, "id.validate <id>")
    return {"id": pos[0], "valid": bool(KEY_RE.fullmatch(pos[0])), "provider": "kg", "format": "KG-<n>"}


# ── pessoas: responsável, seguidor e solicitante (SAC-1007) ─────────────────────────────────────────
# O armazém não tem diretório de pessoas: a pessoa é texto (e-mail ou nome) gravado como veio, em x_task.assignee,
# x_task.watchers[] e x_task.requester (campo de 1ª classe aqui; nos adapters remotos ele vira seguidor + linha).
GUARD_MODES = ("warn", "refuse", "off")
OPEN_TYPES_EXCLUDED = ("completed", "canceled")


def setting(key):
    """Do ambiente e, na falta, da configuração do repo lida COMO DADO pelo env-check.sh (--get), nunca executada."""
    val = os.environ.get(key, "").strip()
    cfg = os.environ.get("TM_ENV_FILE", "")
    if not val and cfg:
        r = subprocess.run(["bash", str(HERE.parent / "env-check.sh"), "--env", cfg, "--get", key],
                           capture_output=True, text=True, timeout=15)
        if r.returncode == 4:
            # configuração que existe e não se lê: tratar como vazia faria um `refuse` declarado virar `warn` em silêncio
            raise TmError(f"não dá para ler {key} da configuração do repo (arquivo ilegível): nada foi gravado", 2)
        val = r.stdout.strip() if r.returncode == 0 else ""
    return val


def person(raw):
    p = (raw or "").strip()
    if not p or "\n" in p or "\r" in p:
        raise TmError("pessoa vazia ou com quebra de linha: passe e-mail ou nome", 2)
    if p.lower() == "me" and os.environ.get("KG_PERSON_ME") != "remote":
        # KG_PERSON_ME=remote: o quota-fallback.py guarda `me` como veio, e o provider remoto o resolve no sync
        # nos adapters remotos `me` é o dono da chave; o armazém não tem chave, e gravar o texto «me» tiraria o card do medidor
        raise TmError("o armazém kg não tem dono de chave: `me` não resolve aqui; passe e-mail ou nome", 2)
    return p


def assignee_guard(o):
    """Card sem responsável: aviso por padrão; recusa (rc 2, antes de gravar) só com TM_ASSIGNEE_GUARD=refuse."""
    mode = (setting("TM_ASSIGNEE_GUARD") or "warn").lower()
    if mode not in GUARD_MODES:
        raise TmError(f"TM_ASSIGNEE_GUARD inválido: '{mode}' (warn, refuse ou off)", 2)
    if o.get("assignee") or mode == "off":
        return
    if mode == "refuse":
        raise TmError("item.create sem --assignee: este repo declara TM_ASSIGNEE_GUARD=refuse e card não nasce sem "
                      "responsável. Passe --assignee <pessoa>; nada foi gravado", 2)
    print("tm(kg): aviso: item.create sem --assignee, o card nasce sem responsável "
          "(--assignee <pessoa>; TM_ASSIGNEE_GUARD=refuse recusa, off silencia)", file=sys.stderr)


def person_view(p):
    """A forma comum aos três executáveis: {id, name, email}; no kg a pessoa é texto, então os três vêm dele."""
    return {"id": p, "name": p, "email": p if "@" in p else None} if p else None


def people_of(key, node):
    xt = node["x_task"]
    return {"issue": key, "title": node.get("label", ""), "assignee": person_view(xt.get("assignee")),
            "watchers": [person_view(w) for w in xt.get("watchers", [])], "requester": xt.get("requester")}


def v_assignee_set(args):
    o, pos = opts(args, ["expected_sha256"], flags=("clear",))
    if len(pos) != (1 if o.get("clear") else 2):
        raise TmError("uso: tm.sh assignee.set <KG-n> <pessoa> | assignee.set <KG-n> --clear", 2)
    want = None if o.get("clear") else person(pos[1])

    def change(node, ts):
        xt = node["x_task"]
        if xt.get("assignee") != want:
            if want is None:
                xt.pop("assignee", None)
            else:
                xt["assignee"] = want
            return {"verified": True}
        return UNCHANGED
    out = mutate(pos[0], change, f"tm assignee.set {pos[0]}", expected=o.get("expected_sha256"))
    doc, _ = load(store(), pos[0])
    return {**out, **people_of(pos[0], card_node(doc, pos[0]))}


def v_watcher_add(args):
    _, pos = opts(args, [])
    need(pos, 2, "watcher.add <KG-n> <pessoa>")
    who = person(pos[1])

    def change(node, ts):
        ws = node["x_task"].setdefault("watchers", [])
        if who not in ws:
            ws.append(who)
            return {"verified": True}
        return UNCHANGED
    out = mutate(pos[0], change, f"tm watcher.add {pos[0]}", retry=True)
    doc, _ = load(store(), pos[0])
    return {**out, **people_of(pos[0], card_node(doc, pos[0]))}


def v_assignee_list(args):
    _, pos = opts(args, [])
    if len(pos) > 1:
        raise TmError("uso: tm.sh assignee.list [<KG-n>]", 2)
    if pos:
        key = check_key(pos[0])
        doc, _ = load(store(), key)
        return people_of(key, card_node(doc, key))
    seen = set()
    for _, n in all_cards(store()):
        xt = n["x_task"]
        for p in [xt.get("assignee"), xt.get("requester"), *xt.get("watchers", [])]:
            if p:
                seen.add(p)
    people = [person_view(p) for p in sorted(seen)]
    return {"count": len(people), "truncated": False, "people": people,
            "note": "o armazém não tem diretório de pessoas: estas são as citadas nos cards"}


def v_assignee_unassigned(args):
    o, pos = opts(args, ["project", "state_type", "limit", "format"])
    if pos:
        raise TmError("uso: tm.sh assignee.unassigned [--project P] [--state-type a,b] [--limit N] [--format tsv|json]", 2)
    fmt = o.get("format", "tsv")
    if fmt not in ("tsv", "json"):
        raise TmError(f"--format inválido: '{fmt}' (tsv ou json)", 2)
    try:
        lim = int(o.get("limit", "500"))
    except ValueError:
        raise TmError("--limit precisa ser inteiro", 2)
    if lim <= 0:
        raise TmError("--limit precisa ser ≥ 1", 2)
    known = {t for t, _ in STATES.values()} | {"triage"}
    types = {t.strip().lower() for t in o["state_type"].split(",")} if o.get("state_type") else None
    if types and not types <= known:
        raise TmError(f"--state-type desconhecido: {', '.join(sorted(types - known))}", 2)
    rows = []
    for key, node in sorted(all_cards(store()), key=lambda kn: key_num(kn[0])):
        xt = node["x_task"]
        stype = STATES.get(xt["state"], ("backlog", "open"))[0]
        if xt.get("assignee"):
            continue
        if (types and stype not in types) or (not types and stype in OPEN_TYPES_EXCLUDED):
            continue
        if o.get("project") and xt.get("project") != o["project"]:
            continue
        rows.append({"id": key, "title": node.get("label", ""), "state": xt["state"],
                     "created_at": xt.get("created_at"), "url": None})
    truncated = len(rows) > lim
    rows = rows[:lim]
    if truncated:
        print(f"tm(kg): assignee.unassigned truncado em {lim} card(s); suba --limit", file=sys.stderr)
    if fmt == "json":
        print(json.dumps({"count": len(rows), "truncated": truncated, "issues": rows}, ensure_ascii=False))
    else:
        print("id\ttitle\tstate\tcreated_at\turl")
        for r in rows:
            print("\t".join(re.sub(r"[\t\r\n]+", " ", str(r[k] or "")) for k in ("id", "title", "state", "created_at", "url")))
    raise SystemExit(3 if rows else 0)


VERBS = {"item.create": v_item_create, "item.read": v_item_read, "item.update": v_item_update,
         "item.list": v_item_list, "hierarchy.subtask_create": v_subtask_create,
         "hierarchy.subtask_list": v_subtask_list, "status.transition": v_status_transition,
         "comment.add": v_comment_add, "comment.list": v_comment_list, "search.query": v_search_query,
         "project.list": v_project_list, "project.read": v_project_read, "assignee.set": v_assignee_set,
         "assignee.list": v_assignee_list, "watcher.add": v_watcher_add, "assignee.unassigned": v_assignee_unassigned,
         "id.validate": v_id_validate, "link.create": v_link_create,
         "priority.set": v_priority_set,
         "estimate.points": v_estimate_points, "estimate.points_read": v_estimate_points_read}
assert sorted(VERBS) == sorted(CAPABILITIES)


def main(argv):
    if argv[:1] == ["--capabilities"]:
        print("\n".join(CAPABILITIES))
        return 0
    if not argv or argv[0] not in VERBS:
        print(f"tm(kg): verbo '{argv[0] if argv else ''}' não implementado (verbos: {', '.join(CAPABILITIES)})",
              file=sys.stderr)
        return 2
    load_store()
    try:
        out = VERBS[argv[0]](argv[1:])
    except TmError as exc:
        print(f"tm(kg): {exc}", file=sys.stderr)
        if exc.extra:
            print(json.dumps({"ok": False, **exc.extra}, ensure_ascii=False))
        return exc.rc
    except kg_store.StoreError as exc:
        print(f"tm(kg): armazém recusou: {exc}", file=sys.stderr)
        return 1
    print(json.dumps(out, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
