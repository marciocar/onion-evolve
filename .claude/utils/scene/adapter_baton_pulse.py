#!/usr/bin/env python3
"""adapter_baton_pulse.py: reads the baton-pulse snapshot and resolves a scene.v1 into actor states (SAC-1154).

Usage:
  python3 -I adapter_baton_pulse.py <scene.yaml> [--tsv <pulse-latest.tsv>]

Without --tsv the snapshot is ${BATON_STATE_DIR:-$XDG_STATE_HOME/onion/baton}/pulse-latest.tsv, the file that
`.claude/validation/baton-pulse.sh --snapshot` writes (and `ops/baton-pulse-timer.sh` (core-only) schedules in the core).
The `.meta` next to it (pulse-latest.meta) is read when present.

Output: one JSON object on stdout:
  {"scene": id, "source": "baton-pulse", "status": "measured" | "degraded" | "unmeasured" | "stale",
   "rev": sha256 of the TSV or null, "at": ISO time of the snapshot or null, "age_s": int or null,
   "reason": text when not measured, "attention": n,
   "actors": [{"id", "title", "station", "state", "class", "sentence", "attention", "visual", "matches", "row"}]}

Exit codes:
  0  measured (also degraded or stale: the JSON says which, the viewer turns the live dot amber)
  0  unmeasured when the snapshot file is missing: every actor gets state "unmeasured", never an empty scene
  1  refused: the TSV header is not the contract header (the snapshot changed shape: never guess columns)
  2  could not measure: usage, scene unreadable or invalid (run scene_lint.py), PyYAML missing

Read only: this adapter never writes, never runs baton-pulse.sh and never calls the network.
"""
import datetime as _dt
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import scene_lint  # noqa: E402  (same folder; -I does not add it)

# The column header is the snapshot CONTRACT (baton-pulse.sh: SNAPSHOT_HEADER). If it changes there, it changes here
# in the same PR; the bench (run_scene_selftests) compares both.
CONTRACT_HEADER = ["kind", "ref", "class", "repo", "idle_min", "queue", "source", "detail"]
UNMEASURED = {"sentence": "Não medido: sem retrato do pulso", "visual": {"pose": "away", "color": "#9AA0A8", "badge": "none"}}


def default_tsv():
    base = os.environ.get("BATON_STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state"), "onion", "baton")
    return os.path.join(base, "pulse-latest.tsv")


def read_meta(path):
    meta = {}
    try:
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.rstrip("\n")
                if "=" in line:
                    k, v = line.split("=", 1)
                    meta[k.strip()] = v.strip()
                elif "\t" in line:
                    k, v = line.split("\t", 1)
                    meta[k.strip()] = v.strip()
    except OSError:
        return None
    return meta


def _iso_mtime(path):
    st = os.stat(path)
    return _dt.datetime.fromtimestamp(st.st_mtime, _dt.timezone.utc).replace(microsecond=0).isoformat(), st.st_mtime


def human_age(seconds):
    """3 h 05 min, 20 min, 45 s: the live dot is read by a person, not by a parser."""
    seconds = int(seconds)
    if seconds < 60:
        return f"{seconds} s"
    minutes = seconds // 60
    if minutes < 60:
        return f"{minutes} min"
    return f"{minutes // 60} h {minutes % 60:02d} min"


def resolve(scene, tsv_path, now=None):
    now = now if now is not None else _dt.datetime.now(_dt.timezone.utc).timestamp()
    states = scene.get("states") or {}
    src = (scene.get("sources") or {}).get("baton-pulse") or {}
    stale_after = src.get("stale_after")
    result = {"scene": scene.get("id"), "source": "baton-pulse", "status": "measured", "rev": None, "at": None,
              "age_s": None, "reason": "", "stale_after": stale_after, "attention": 0, "actors": []}

    rows, raw = None, None
    try:
        with open(tsv_path, "rb") as fh:
            raw = fh.read()
    except FileNotFoundError:
        result["status"] = "unmeasured"
        result["reason"] = "o retrato pulse-latest.tsv não existe: agende o baton-pulse --snapshot (veja a KB scene-projection)"
    except OSError as exc:  # unreadable or vanished between runs: say so, never keep showing the last good state
        result["status"] = "unmeasured"
        result["reason"] = f"o retrato pulse-latest.tsv não pôde ser lido ({type(exc).__name__})"
    if raw is not None:
        result["rev"] = hashlib.sha256(raw).hexdigest()
        lines = raw.decode("utf-8", errors="replace").splitlines()
        header = lines[0].split("\t") if lines else []
        if header != CONTRACT_HEADER:
            return None, f"cabeçalho do retrato fora do contrato: lido {header!r}, esperado {CONTRACT_HEADER!r}"
        rows = [dict(zip(CONTRACT_HEADER, ln.split("\t"))) for ln in lines[1:] if ln.strip()]
        try:
            result["at"], mtime = _iso_mtime(tsv_path)
        except OSError:
            result["at"], mtime = None, now
        meta = read_meta(os.path.splitext(tsv_path)[0] + ".meta")
        # The .meta and the .tsv are swapped by two renames, not one: a .meta from the previous round must not lend its
        # time or its verdict to the new .tsv. baton-pulse.sh writes state_sha in the .meta and `sha\t<state>` as the
        # TSV's last line; when both exist and differ, the .meta is ignored.
        tsv_sha = next((r.get("ref") for r in reversed(rows) if r.get("kind") == "sha"), None)
        if meta and meta.get("state_sha") and tsv_sha and meta["state_sha"] != tsv_sha:
            meta = None
        if meta:
            # baton-pulse.sh writes key=value lines: at (ISO UTC, AAAA-MM-DDTHH:MM:SSZ), rc, sha, duration_s
            if meta.get("at"):
                try:
                    mtime = _dt.datetime.strptime(meta["at"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=_dt.timezone.utc).timestamp()
                    result["at"] = meta["at"]
                except ValueError:
                    pass
            if str(meta.get("rc", "0")) == "3":
                result["status"] = "degraded"
                result["reason"] = "o pulso gravou o retrato degradado (rc 3): parte das fontes não foi medida"
        # the TSV's own machine line is the race-free verdict (the same one baton-pulse.sh uses to write rc=3)
        measure = next((r for r in rows if r.get("kind") == "measure" and r.get("ref") == "sessions"), None)
        if measure and measure.get("class") == "DEGRADED":
            result["status"] = "degraded"
            result["reason"] = "o pulso gravou o retrato degradado: as sessões não foram medidas"
        result["age_s"] = int(max(0, now - mtime))
        if result["status"] == "measured" and isinstance(stale_after, int) and result["age_s"] > stale_after:
            result["status"] = "stale"
            result["reason"] = f"o retrato tem {human_age(result['age_s'])}, acima do limite de {human_age(stale_after)} da fonte"

    for actor in scene.get("actors") or []:
        b = actor.get("binding") or {}
        entry = {"id": actor.get("id"), "title": actor.get("title"), "station": actor.get("station"),
                 "class": None, "matches": 0, "row": None}
        if rows is None:
            st_id, st = "unmeasured", UNMEASURED
        else:
            hits = [r for r in rows if r.get("kind") == b.get("kind")
                    and all(r.get(k) == v for k, v in (b.get("match") or {}).items())]
            entry["matches"] = len(hits)
            if hits:
                row = hits[0]
                entry["class"] = row.get("class")
                entry["row"] = {"ref": row.get("ref"), "idle_min": row.get("idle_min"), "queue": row.get("queue"),
                                "detail": row.get("detail")}
                st_id = (b.get("map") or {}).get(row.get("class"), scene.get("default_state"))
            else:
                st_id = "absent"
            st = states.get(st_id) or {"sentence": "Sem linha no retrato para este ator",
                                       "visual": {"pose": "away", "color": "#5A5F66", "badge": "none"}}
        entry.update({"state": st_id, "sentence": st.get("sentence", ""), "attention": bool(st.get("attention")),
                      "visual": st.get("visual") or {}})
        result["attention"] += 1 if entry["attention"] else 0
        result["actors"].append(entry)
    return result, None


def main(argv):
    args, tsv = [], None
    it = iter(argv)
    for a in it:
        if a == "--tsv":
            tsv = next(it, None)
        else:
            args.append(a)
    if len(args) != 1 or (tsv is None and "--tsv" in argv):
        print("usage: adapter_baton_pulse.py <scene.yaml> [--tsv <pulse-latest.tsv>]", file=sys.stderr)
        return 2
    try:
        scene = scene_lint.load_yaml(args[0])
        with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
            schema = json.load(fh)
    except Exception as exc:
        print(f"baton-pulse adapter: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    try:
        defects = scene_lint.lint(scene, schema)
    except Exception as exc:
        print(f"baton-pulse adapter: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if defects:
        print(f"baton-pulse adapter: NOT MEASURED: the scene has {len(defects)} defect(s); run scene_lint.py", file=sys.stderr)
        return 2
    result, refusal = resolve(scene, tsv or default_tsv())
    if refusal:
        print(f"baton-pulse adapter: REFUSED: {refusal}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
