#!/usr/bin/env python3
"""scene_lint.py: lint de um arquivo scene.v1 (o contrato de cena do Onion, SAC-1154).

Uso:
  python3 -I scene_lint.py <cena.yaml> [--json]

Códigos de saída:
  0  a cena é válida
  1  a cena tem defeitos (uma linha por defeito: `scene-lint: <código> <caminho>: <mensagem>`)
  2  não mediu (uso, flag desconhecida, arquivo ausente, YAML quebrado, PyYAML ausente)

Três camadas:
  0. arquivo: chave repetida no mesmo mapa YAML é defeito (duplicate-key); o PyYAML ficaria com a última em silêncio;
  1. forma: um validador do subconjunto de JSON Schema (type, required, properties, additionalProperties, items, enum,
     pattern, minimum) lê schema/scene.v1.schema.json, então o arquivo do schema é a fonte única da forma. O pattern
     segue o ECMA do JSON Schema: o `$` final não aceita um \n antes do fim (no `re` do Python aceitaria);
  2. regras: os defeitos nomeados que a forma não exprime, cada um com o próprio código:
       unknown-source               um binding aponta uma fonte que não está em `sources`
       actor-without-binding        um ator não tem binding (sairia sempre «não medido»)
       state-without-sentence       um estado não tem frase humana (o 2D, a dica e o leitor de tela precisam dela)
       source-without-stale-after   uma fonte não tem limite de frescor (o ponto ao vivo nunca ficaria âmbar)
       state-color-reused-by-station a cor de uma estação é a cor de um estado (cor de ordem e cor de estado não se misturam)
       state-color-repeated         dois estados com a mesma cor (a cor é o sinal do estado; repetida, não distingue)
       unknown-state                default_state, um valor do map ou uma transição nomeia um estado não declarado
       unknown-station              um ator está numa sala/estação que não existe
       duplicate-id                 duas salas, duas estações de uma sala ou dois atores com o mesmo id
       repeated-owner-label         o mesmo owner_labels em dois atores: o card dele contaria nos dois postos (KG-vps-744)
       unknown-kind                 o binding pede um kind que o retrato da fonte nunca emite (nunca casaria)
       empty-match                  o binding tem match vazio (casaria a 1ª linha do kind, de qualquer repo)
       unknown-class                uma chave do map não é classe da linha session do retrato (nunca seria usada)
       attention-without-next       um estado com attention não declara next.who=you (a cápsula conta o que espera o dono; KG-114)
       needs-you-without-attention  um estado com next.who=you não tem attention (o sinal verde e a cápsula divergiriam; KG-114)
       owner-state-from-measure     um estado declara next.who=you: o estado vem sempre da medição, e só um pedido na mesa (o
                                    `calls`) chama o dono; sessão ociosa ou fora do ar é da batuta (KG-vps-634)
       idle-state-as-working        o map de uma classe que não é ACTIVE, o default_state, `absent` ou `unmeasured` dá um estado com
                                    next.who=agent: quem desenha acende a luz de trabalho em sessão que não trabalha (KG-vps-634)
       invalid-machine              a machine de uma fonte vira nome de arquivo e sai do padrão fechado (KG-vps-451)
       repeated-machine             duas fontes leem o mesmo retrato: a sessão contaria duas vezes (KG-vps-451)
       unknown-room                 o discover manda as estações geradas para uma sala que não existe (SAC-1513)
       absent-reserved              o estado `absent` é reservado a quem sumiu do retrato: nunca com pose work, e o
                                    map do discover não manda uma classe medida para ele (SAC-1513)
O bloco `discover` (SAC-1513) também passa por unknown-source, unknown-state e unknown-class, com o caminho $.discover.
Os defeitos de unknown-source a duplicate-id são os selados em D_CODETAVERN_VERDICT
(docs/evolution/dissect/codetavern-factory-2026-12/); os quatro últimos e o duplicate-key vêm do achado 3 do SAC-1154,
curado no KG-76. A lista de kinds e de classes é a do adaptador (adapter_baton_pulse.SNAPSHOT_KINDS e
SESSION_CLASSES), que a bancada compara com o baton-pulse.sh. As classes dos outros kinds são abertas e não se conferem.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True  # o import tardio do adaptador não cria __pycache__ (KG-76)
SCHEMA_PATH = os.path.join(HERE, "schema", "scene.v1.schema.json")


def _type_ok(value, t):
    if isinstance(t, list):
        return any(_type_ok(value, x) for x in t)
    if t == "null":
        return value is None
    if t == "object":
        return isinstance(value, dict)
    if t == "array":
        return isinstance(value, list)
    if t == "string":
        return isinstance(value, str)
    if t == "integer":
        return isinstance(value, int) and not isinstance(value, bool)
    if t == "boolean":
        return isinstance(value, bool)
    return True


def _ecma_pattern(pattern):
    """O `$` final do JSON Schema (ECMA, sem a flag m) só casa no fim; no `re` casaria antes de um \\n final."""
    if pattern.endswith("$") and not pattern.endswith("\\$"):
        return pattern[:-1] + r"\Z"
    return pattern


def shape_errors(value, schema, path="$"):
    """Valida `value` contra o subconjunto de JSON Schema usado pelo scene.v1.schema.json."""
    errs = []
    t = schema.get("type")
    if t and not _type_ok(value, t):
        return [("shape", path, f"expected {t}, got {type(value).__name__}")]
    if "enum" in schema and value not in schema["enum"]:
        errs.append(("shape", path, f"value {value!r} not in {schema['enum']}"))
    if "pattern" in schema and isinstance(value, str) and not re.search(_ecma_pattern(schema["pattern"]), value):
        errs.append(("shape", path, f"value {value!r} does not match {schema['pattern']}"))
    if "minLength" in schema and isinstance(value, str) and not value.strip() and schema["minLength"] > 0:
        errs.append(("shape", path, "value is empty"))
    if "maxLength" in schema and isinstance(value, str) and len(value) > schema["maxLength"]:
        errs.append(("shape", path, f"value has {len(value)} characters, above maxLength {schema['maxLength']}"))
    if "minimum" in schema and isinstance(value, int) and value < schema["minimum"]:
        errs.append(("shape", path, f"value {value} below minimum {schema['minimum']}"))
    if isinstance(value, dict):
        props = schema.get("properties", {})
        for req in schema.get("required", []):
            if req not in value:
                errs.append(("shape", path, f"missing required key {req!r}"))
        extra = schema.get("additionalProperties", True)
        for k, v in value.items():
            sub = f"{path}.{k}"
            if k in props:
                errs.extend(shape_errors(v, props[k], sub))
            elif extra is False:
                errs.append(("shape", sub, "unknown key"))
            elif isinstance(extra, dict):
                errs.extend(shape_errors(v, extra, sub))
    if isinstance(value, list) and "items" in schema:
        for i, v in enumerate(value):
            errs.extend(shape_errors(v, schema["items"], f"{path}[{i}]"))
    return errs


def rule_errors(scene):
    errs = []
    sources = scene.get("sources") or {}
    states = scene.get("states") or {}
    rooms = scene.get("rooms") or []

    for sid, src in sources.items():
        if not isinstance(src, dict) or "stale_after" not in src:
            errs.append(("source-without-stale-after", f"$.sources.{sid}", "declare stale_after (seconds) so the live dot can turn amber"))
        # vira nome de arquivo (KG-vps-451): a régua é a do adaptador, não uma cópia
        if isinstance(src, dict) and "machine" in src and _adapter().machine_tsv(src["machine"]) is None:
            errs.append(("invalid-machine", f"$.sources.{sid}.machine", "use only lowercase letters, digits and single inner hyphens (up to 63)"))

    pulse = [s for s in sources.values() if isinstance(s, dict) and s.get("adapter") == "baton-pulse"]
    names = [str(s.get("machine")) for s in pulse]
    if any("machine" in s for s in pulse) and len(set(names)) != len(names):
        errs.append(("repeated-machine", "$.sources", "one source per machine, and only one without machine (the local one)"))

    state_colors = {}
    for st_id, st in states.items():
        if not isinstance(st, dict):
            continue
        if not str(st.get("sentence") or "").strip():
            errs.append(("state-without-sentence", f"$.states.{st_id}", "declare a short human sentence"))
        nxt = st.get("next")
        you = isinstance(nxt, dict) and nxt.get("who") == "you"
        if st.get("attention") and not you:
            errs.append(("attention-without-next", f"$.states.{st_id}",
                         "remove attention from the state: only an open request (calls) lights it, together with next.who=you"))
        if you and not st.get("attention"):
            errs.append(("needs-you-without-attention", f"$.states.{st_id}",
                         "remove next.who=you from the state: only an open request (calls) sets it, together with attention"))
        if you:
            errs.append(("owner-state-from-measure", f"$.states.{st_id}",
                         "a state always comes from the snapshot, and only an open request (calls) may ask the owner; use system"))
        color = str(((st.get("visual") or {}).get("color")) or "").lower()
        if color:
            if color in state_colors:
                errs.append(("state-color-repeated", f"$.states.{st_id}",
                             f"color {color} is already the color of state {state_colors[color]!r}"))
            state_colors.setdefault(color, st_id)

    def no_false_work(st_id, path):
        st = states.get(st_id) if isinstance(st_id, str) else None
        nxt = st.get("next") if isinstance(st, dict) else None
        if isinstance(nxt, dict) and nxt.get("who") == "agent":
            errs.append(("idle-state-as-working", path,
                         f"state {st_id!r} says that a session is working (next.who=agent), and only class ACTIVE is; use system"))

    ds = scene.get("default_state")
    no_false_work(ds, "$.default_state")
    for reserved in ("absent", "unmeasured"):   # o adaptador chega a estes dois sem map
        no_false_work(reserved, f"$.states.{reserved}")
    if ds is not None and ds not in states:
        errs.append(("unknown-state", "$.default_state", f"state {ds!r} is not declared"))

    stations = set()
    room_ids = set()
    for ri, room in enumerate(rooms):
        if not isinstance(room, dict):
            continue
        rid = room.get("id")
        if rid in room_ids:
            errs.append(("duplicate-id", f"$.rooms[{ri}]", f"room id {rid!r} repeated"))
        room_ids.add(rid)
        seen = set()
        for si, stn in enumerate(room.get("stations") or []):
            if not isinstance(stn, dict):
                continue
            sid = stn.get("id")
            if sid in seen:
                errs.append(("duplicate-id", f"$.rooms[{ri}].stations[{si}]", f"station id {sid!r} repeated in room {rid!r}"))
            seen.add(sid)
            stations.add(f"{rid}/{sid}")
            color = str(stn.get("color") or "").lower()
            if color and color in state_colors:
                errs.append(("state-color-reused-by-station", f"$.rooms[{ri}].stations[{si}]",
                             f"color {color} is the color of state {state_colors[color]!r}"))

    actor_ids, label_of = set(), {}
    for ai, actor in enumerate(scene.get("actors") or []):
        if not isinstance(actor, dict):
            continue
        p = f"$.actors[{ai}]"
        aid = actor.get("id")
        if aid in actor_ids:
            errs.append(("duplicate-id", p, f"actor id {aid!r} repeated"))
        actor_ids.add(aid)
        for label in sorted({x.lower() for x in actor.get("owner_labels") or []}):
            if label in label_of:
                errs.append(("repeated-owner-label", f"{p}.owner_labels", f"label {label!r} is already declared by actor {label_of[label]!r}"))
            label_of.setdefault(label, aid)
        if actor.get("station") not in stations:
            errs.append(("unknown-station", f"{p}.station", f"{actor.get('station')!r} is not a room/station of this scene"))
        b = actor.get("binding")
        if not isinstance(b, dict):
            errs.append(("actor-without-binding", p, f"actor {aid!r} has no binding to a source"))
            continue
        if b.get("source") not in sources:
            errs.append(("unknown-source", f"{p}.binding.source", f"source {b.get('source')!r} is not declared in sources"))
        for cls, st in (b.get("map") or {}).items():
            if st not in states:
                errs.append(("unknown-state", f"{p}.binding.map.{cls}", f"state {st!r} is not declared"))
        if not b.get("match"):
            errs.append(("empty-match", f"{p}.binding.match", "an empty match takes the first row of the kind, from any repo"))
        adapter = ((sources.get(b.get("source")) or {}) if isinstance(sources.get(b.get("source")), dict) else {}).get("adapter")
        if adapter == "baton-pulse":
            kinds, session_classes = _baton_pulse_contract()
            if b.get("kind") not in kinds:
                errs.append(("unknown-kind", f"{p}.binding.kind", f"kind {b.get('kind')!r} is never written by baton-pulse --tsv"))
            elif b.get("kind") == "session":
                for cls, st in (b.get("map") or {}).items():
                    if cls != "ACTIVE":
                        no_false_work(st, f"{p}.binding.map.{cls}")
                    if cls not in session_classes:
                        errs.append(("unknown-class", f"{p}.binding.map.{cls}",
                                     f"class {cls!r} is not a session class of baton-pulse ({', '.join(session_classes)})"))

    absent = states.get("absent")
    if isinstance(absent, dict) and (absent.get("visual") or {}).get("pose") == "work":
        errs.append(("absent-reserved", "$.states.absent", "absent is who left the snapshot: never pose work"))
    disc = scene.get("discover")
    if isinstance(disc, dict):
        asked = disc.get("source") if isinstance(disc.get("source"), list) else [disc.get("source")]
        for name in asked or [None]:
            src = sources.get(name) if isinstance(name, str) else None
            if not isinstance(src, dict) or src.get("adapter") != "baton-pulse":
                errs.append(("unknown-source", "$.discover.source", f"source {name!r} is not a baton-pulse source of this scene"))
        if disc.get("room_default") not in room_ids:
            errs.append(("unknown-room", "$.discover.room_default", f"room {disc.get('room_default')!r} is not declared in rooms"))
        _, session_classes = _baton_pulse_contract()
        for cls, st in (disc.get("map") or {}).items():
            if cls != "ACTIVE":
                no_false_work(st, f"$.discover.map.{cls}")
            if cls not in session_classes:
                errs.append(("unknown-class", f"$.discover.map.{cls}",
                             f"class {cls!r} is not a session class of baton-pulse ({', '.join(session_classes)})"))
            if st == "absent":
                errs.append(("absent-reserved", f"$.discover.map.{cls}", "a measured class never maps to absent"))
            elif st not in states:
                errs.append(("unknown-state", f"$.discover.map.{cls}", f"state {st!r} is not declared"))

    for ti, tr in enumerate(scene.get("transitions") or []):
        if not isinstance(tr, dict):
            continue
        for end in ("from", "to"):
            if tr.get(end) not in states:
                errs.append(("unknown-state", f"$.transitions[{ti}].{end}", f"state {tr.get(end)!r} is not declared"))
    return errs


def _adapter():
    """O adaptador, por import tardio: ele importa este módulo."""
    if HERE not in sys.path:
        sys.path.insert(0, HERE)  # o -I não põe a pasta do script no caminho
    import adapter_baton_pulse  # noqa: E402
    return adapter_baton_pulse


def _baton_pulse_contract():
    """Os kinds e as classes de sessão do retrato, lidos do adaptador."""
    return _adapter().SNAPSHOT_KINDS, _adapter().SESSION_CLASSES


class DuplicateKey(ValueError):
    """Chave repetida no mesmo mapa YAML: defeito do arquivo (rc 1), não falha de leitura (rc 2)."""

    def __init__(self, key, line):
        super().__init__(f"key {key!r} repeated in the same mapping (line {line})")
        self.key, self.line = key, line


def lint(scene, schema):
    errs = shape_errors(scene, schema)
    # as regras supõem a forma: com defeito de forma elas tropeçariam num tipo errado e cairiam (um rc 1 que não diz
    # nada). Cure a forma primeiro; as regras rodam na passada seguinte.
    if isinstance(scene, dict) and not errs:
        errs.extend(rule_errors(scene))
    return errs


def load_yaml(path):
    """Carrega a cena com o SafeLoader, recusando chave repetida no mesmo mapa (DuplicateKey)."""
    try:
        import yaml  # PyYAML: já é dependência do core (kg-ssot)
    except ImportError:
        raise RuntimeError("PyYAML is not installed")

    class _Loader(yaml.SafeLoader):
        pass

    def _mapping(loader, node, deep=False):
        # confere as chaves escritas no próprio mapa, antes do flatten do merge (<<): a chave que sobrescreve um
        # merge é o uso pretendido da âncora, não repetição
        seen = set()
        for key_node, _ in node.value:
            if key_node.tag == "tag:yaml.org,2002:merge":
                continue
            key = loader.construct_object(key_node, deep=True)
            if key in seen:
                raise DuplicateKey(key, key_node.start_mark.line + 1)
            seen.add(key)
        return yaml.SafeLoader.construct_mapping(loader, node, deep=deep)

    _Loader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _mapping)
    with open(path, encoding="utf-8") as fh:
        return yaml.load(fh, Loader=_Loader)  # noqa: S506  (o _Loader herda do SafeLoader)


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    flags = [a for a in argv if a.startswith("--")]
    as_json = "--json" in flags
    # flag desconhecida é uso errado (rc 2), nunca «ok» (achado 6 do SAC-1154: `--jsno` saía rc 0 sem o JSON)
    if len(args) != 1 or any(f != "--json" for f in flags):
        print("usage: scene_lint.py <scene.yaml> [--json]", file=sys.stderr)
        return 2
    try:
        scene = load_yaml(args[0])
        with open(SCHEMA_PATH, encoding="utf-8") as fh:
            schema = json.load(fh)
    except DuplicateKey as exc:  # vem antes do ValueError: é defeito do arquivo (rc 1), não falha de leitura
        defects = [{"code": "duplicate-key", "path": f"line {exc.line}", "message": str(exc)}]
        if as_json:
            print(json.dumps({"file": args[0], "ok": False, "defects": defects}, ensure_ascii=False))
        else:
            print(f"scene-lint: duplicate-key line {exc.line}: {exc}")
        return 1
    except (OSError, RuntimeError, ValueError) as exc:
        print(f"scene-lint: NOT MEASURED: {exc}", file=sys.stderr)
        return 2
    except Exception as exc:  # os erros de parse do YAML têm classe própria por versão do PyYAML
        print(f"scene-lint: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    try:
        errs = lint(scene, schema)
    except Exception as exc:  # um defeito que a forma não pegou nunca pode sair como «tem defeitos» (rc 1)
        print(f"scene-lint: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if as_json:
        print(json.dumps({"file": args[0], "ok": not errs,
                          "defects": [{"code": c, "path": p, "message": m} for c, p, m in errs]}, ensure_ascii=False))
    else:
        for c, p, m in errs:
            print(f"scene-lint: {c} {p}: {m}")
        if not errs:
            print(f"scene-lint: ok {args[0]}")
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
