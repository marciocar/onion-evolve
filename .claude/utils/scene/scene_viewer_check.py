#!/usr/bin/env python3
"""scene_viewer_check.py: static guard of the scene viewers (SAC-1211).

Usage:
  python3 -I scene_viewer_check.py [<viewer-dir>]      (default: viewer/ next to this file)

Rules (each one has a case and a mutant in run_scene_selftests):
  external-url     no http(s) URL outside loopback in viewer/ (*.html, *.js, *.css), and no protocol-relative
                   src/href/url()/import: the viewer never depends on an external service (no CDN). The only
                   accepted non-loopback URL is the SVG XML namespace, an identifier the browser never fetches.
  3d-own-state     scene3d.js reads the scene only through /api/scene and /api/state (one fetch, inside getJSON),
                   keeps no store of its own (no storage, socket or dynamic import) and never derives an actor's look
                   from anything but the adapter's state function: no scene.states, binding, stale_after or measured
                   class names, and the pose comes from the actor's visual.
  3d-no-fallback   scene3d.js falls back to the 2D (location.replace to /?3d=no-webgl) when WebGL is missing.
                   This is the static half; the bench also measures it in a headless browser when one exists.

Exit codes: 0 clean · 1 at least one defect (one line per defect: «viewer-check: <code> <file>: <message>») ·
2 could not measure (viewer dir or scene3d.js missing).
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LOOPBACK = {"127.0.0.1", "localhost", "[::1]"}
NAMESPACES = {"http://www.w3.org/2000/svg"}   # identifiers, never fetched
URL_RE = re.compile(r"https?://[^\s'\"`)<>]+", re.I)
PROTO_RELATIVE_RE = re.compile(r"""(?:\b(?:src|href|action)\s*=\s*["']?|url\(\s*["']?|\bfrom\s*["']|import\(\s*["'])//""", re.I)
FORBIDDEN_3D = [
    (re.compile(r"\b(?:XMLHttpRequest|WebSocket|EventSource|localStorage|sessionStorage|indexedDB)\b"), "keeps or fetches state outside /api/state"),
    (re.compile(r"\bimport\s*\("), "dynamic import"),
    (re.compile(r"\bscene\.states\b"), "reads scene.states: the look must come from the actor's state function"),
    (re.compile(r"\bbinding\b"), "reads a binding: resolving classes is the adapter's job"),
    (re.compile(r"\bstale_after\b"), "computes staleness: the adapter's status says it"),
    (re.compile(r"\b(?:ACTIVE|IDLE_WITH_QUEUE|IDLE_WITH_BACKLOG|IDLE_NO_QUEUE|UNREACHABLE|PARKED|PARK_UNMEASURED)\b"), "names a measured class"),
]
FALLBACK_CALL = "if (!gl) { fallback2D(); return; }"
FALLBACK_TARGET = "location.replace('/?3d=no-webgl')"


def host_of(url):
    rest = url.split("://", 1)[1]
    host = rest.split("/", 1)[0].split("?", 1)[0].split("#", 1)[0]
    if host.startswith("["):
        return host.split("]", 1)[0] + "]"
    return host.split(":", 1)[0].lower()


def check(viewer):
    defects = []
    names = sorted(n for n in os.listdir(viewer) if n.endswith((".html", ".js", ".css")))
    for name in names:
        with open(os.path.join(viewer, name), encoding="utf-8") as fh:
            text = fh.read()
        for m in URL_RE.finditer(text):
            url = m.group(0).rstrip(".,;")
            if url in NAMESPACES or host_of(url) in LOOPBACK:
                continue
            defects.append(("external-url", name, f"external URL {url!r}: the viewer must not depend on an external service"))
        for m in PROTO_RELATIVE_RE.finditer(text):
            defects.append(("external-url", name, f"protocol-relative reference near {text[m.start():m.end() + 30]!r}"))
    js3d = os.path.join(viewer, "scene3d.js")
    with open(js3d, encoding="utf-8") as fh:
        src = fh.read()
    for rx, why in FORBIDDEN_3D:
        for m in rx.finditer(src):
            defects.append(("3d-own-state", "scene3d.js", f"{m.group(0)!r}: {why}"))
    fetches = len(re.findall(r"\bfetch\s*\(", src))
    if fetches != 1:
        defects.append(("3d-own-state", "scene3d.js", f"{fetches} fetch() calls: exactly one, inside getJSON, is expected"))
    for m in re.finditer(r"\bgetJSON\(\s*(['\"`])([^'\"`]*)", src):
        if not (m.group(2).startswith("/api/scene") or m.group(2).startswith("/api/state")):
            defects.append(("3d-own-state", "scene3d.js", f"getJSON({m.group(2)!r}): only /api/scene and /api/state are read"))
    if not re.search(r"\ba\.visual\b", src):
        defects.append(("3d-own-state", "scene3d.js", "the pose is not read from the actor's visual"))
    if src.count(FALLBACK_CALL) != 1 or FALLBACK_TARGET not in src:
        defects.append(("3d-no-fallback", "scene3d.js", f"missing {FALLBACK_CALL!r} with fallback2D doing {FALLBACK_TARGET}"))
    return defects


def main(argv):
    viewer = argv[0] if argv else os.path.join(HERE, "viewer")
    if not os.path.isdir(viewer) or not os.path.isfile(os.path.join(viewer, "scene3d.js")):
        print(f"viewer-check: NOT MEASURED: {viewer} has no scene3d.js", file=sys.stderr)
        return 2
    try:
        defects = check(viewer)
    except (OSError, UnicodeDecodeError) as exc:
        print(f"viewer-check: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    for code, name, msg in defects:
        print(f"viewer-check: {code} {name}: {msg}")
    return 1 if defects else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
