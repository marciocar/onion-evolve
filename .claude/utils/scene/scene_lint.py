#!/usr/bin/env python3
"""scene_lint.py: lint of a scene.v1 file (the Onion scene contract, SAC-1154).

Usage:
  python3 -I scene_lint.py <scene.yaml> [--json]

Exit codes:
  0  scene is valid
  1  scene has defects (one line per defect: `scene-lint: <code> <path>: <message>`)
  2  could not measure (usage, missing file, YAML parse error, PyYAML missing)

Two layers:
  1. shape: a small subset validator (type, required, properties, additionalProperties, items, enum,
     pattern, minimum) reads schema/scene.v1.schema.json, so the schema file is the single source of the shape;
  2. rules: the named defects that the shape cannot express, each with its own code:
       unknown-source               a binding points to a source not declared in `sources`
       actor-without-binding        an actor has no binding (it would always render as unmeasured)
       state-without-sentence       a state has no human sentence (the 2D, the tooltip and the screen reader need it)
       source-without-stale-after   a source has no freshness limit (the live dot could never turn amber)
       state-color-reused-by-station a station color equals a state color (order color and state color must not mix)
       unknown-state                default_state, a binding map value or a transition names an undeclared state
       unknown-station              an actor sits on a room/station that does not exist
       duplicate-id                 two rooms, two stations of a room or two actors share an id
The defects are the ones sealed in D_CODETAVERN_VERDICT (docs/evolution/dissect/codetavern-factory-2026-12/).
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA_PATH = os.path.join(HERE, "schema", "scene.v1.schema.json")


def _type_ok(value, t):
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


def shape_errors(value, schema, path="$"):
    """Validate `value` against the subset of JSON Schema used by scene.v1.schema.json."""
    errs = []
    t = schema.get("type")
    if t and not _type_ok(value, t):
        return [("shape", path, f"expected {t}, got {type(value).__name__}")]
    if "enum" in schema and value not in schema["enum"]:
        errs.append(("shape", path, f"value {value!r} not in {schema['enum']}"))
    if "pattern" in schema and isinstance(value, str) and not re.search(schema["pattern"], value):
        errs.append(("shape", path, f"value {value!r} does not match {schema['pattern']}"))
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

    state_colors = {}
    for st_id, st in states.items():
        if not isinstance(st, dict):
            continue
        if not str(st.get("sentence") or "").strip():
            errs.append(("state-without-sentence", f"$.states.{st_id}", "declare a short human sentence"))
        color = str(((st.get("visual") or {}).get("color")) or "").lower()
        if color:
            state_colors.setdefault(color, st_id)

    ds = scene.get("default_state")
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

    actor_ids = set()
    for ai, actor in enumerate(scene.get("actors") or []):
        if not isinstance(actor, dict):
            continue
        p = f"$.actors[{ai}]"
        aid = actor.get("id")
        if aid in actor_ids:
            errs.append(("duplicate-id", p, f"actor id {aid!r} repeated"))
        actor_ids.add(aid)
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

    for ti, tr in enumerate(scene.get("transitions") or []):
        if not isinstance(tr, dict):
            continue
        for end in ("from", "to"):
            if tr.get(end) not in states:
                errs.append(("unknown-state", f"$.transitions[{ti}].{end}", f"state {tr.get(end)!r} is not declared"))
    return errs


def lint(scene, schema):
    errs = shape_errors(scene, schema)
    # the rules assume the shape: with a shape defect they would trip on a wrong type and crash (rc 1 that means
    # nothing). Fix the shape first; the rules run on the next pass.
    if isinstance(scene, dict) and not errs:
        errs.extend(rule_errors(scene))
    return errs


def load_yaml(path):
    try:
        import yaml  # PyYAML: already a dependency of the core (kg-ssot)
    except ImportError:
        raise RuntimeError("PyYAML is not installed")
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    as_json = "--json" in argv
    if len(args) != 1:
        print("usage: scene_lint.py <scene.yaml> [--json]", file=sys.stderr)
        return 2
    try:
        scene = load_yaml(args[0])
        with open(SCHEMA_PATH, encoding="utf-8") as fh:
            schema = json.load(fh)
    except (OSError, RuntimeError, ValueError) as exc:
        print(f"scene-lint: NOT MEASURED: {exc}", file=sys.stderr)
        return 2
    except Exception as exc:  # YAML parse errors have their own class per PyYAML version
        print(f"scene-lint: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    try:
        errs = lint(scene, schema)
    except Exception as exc:  # a defect the shape check did not catch must never read as «has defects» (rc 1)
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
