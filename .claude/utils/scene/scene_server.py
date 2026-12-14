#!/usr/bin/env python3
"""scene_server.py: local, read-only viewer of a scene.v1 projection (SAC-1154).

Usage:
  python3 -I scene_server.py --scene <scene.yaml> [--tsv <pulse-latest.tsv>] [--port 4180]
  python3 -I scene_server.py --demo [--port 4180]        (synthetic scene and snapshot from demo/)

Guarantees (each one has a case in run_scene_selftests):
  - binds 127.0.0.1 only (there is no option to change it);
  - refuses a Host header that is not 127.0.0.1:<port> or localhost:<port> with 403 (DNS rebinding);
  - accepts only GET and HEAD; every other method gets 405 and nothing is written anywhere;
  - serves a fixed allowlist of files from viewer/, never a path taken from the URL;
  - /api/state?rev=<rev> answers {"same": true} when nothing changed (conditional polling);
  - every response carries the same security headers (CSP, nosniff, no-store), the stdlib errors included: a malformed
    request line (400), a bad HTTP version (505), HTTP/0.9 (400), a URL or header too long (414, 431) answer short JSON.

Routes: / and /index.html (2D viewer), /3d (3D viewer, falls back to /?3d=no-webgl without WebGL), /scene.js,
/scene3d.js, /scene.css, /api/scene (rooms, stations, states, actor titles), /api/state; any other path answers 404.
"""
import hashlib
import http.server
import json
import os
import sys
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import adapter_baton_pulse  # noqa: E402
import scene_lint  # noqa: E402

BIND = "127.0.0.1"
VIEWER = os.path.join(HERE, "viewer")
STATIC = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/index.html": ("index.html", "text/html; charset=utf-8"),
    "/scene.js": ("scene.js", "text/javascript; charset=utf-8"),
    "/scene.css": ("scene.css", "text/css; charset=utf-8"),
    "/3d": ("index3d.html", "text/html; charset=utf-8"),
    "/scene3d.js": ("scene3d.js", "text/javascript; charset=utf-8"),
}
CSP = "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'"


def public_scene(scene):
    """The part of the scene the browser needs: no bindings (they name repos and columns, not needed to draw)."""
    return {
        "id": scene.get("id"), "title": scene.get("title"),
        "rooms": scene.get("rooms") or [],
        "states": {k: {"sentence": v.get("sentence", ""), "attention": bool(v.get("attention")), "visual": v.get("visual", {})}
                   for k, v in (scene.get("states") or {}).items()},
        "actors": [{"id": a.get("id"), "title": a.get("title"), "station": a.get("station")} for a in scene.get("actors") or []],
        "transitions": scene.get("transitions") or [],
        "sources": {k: {"title": v.get("title", k), "stale_after": v.get("stale_after")} for k, v in (scene.get("sources") or {}).items()},
    }


def make_handler(scene, tsv_path, port):
    allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
    scene_json = json.dumps(public_scene(scene), ensure_ascii=False).encode("utf-8")

    def state_payload():
        result, refusal = adapter_baton_pulse.resolve(scene, tsv_path)
        if refusal:
            result = {"scene": scene.get("id"), "source": "baton-pulse", "status": "refused", "reason": refusal,
                      "rev": None, "at": None, "age_s": None, "attention": 0, "actors": []}
        # the revision covers the snapshot bytes AND the verdict about them (a file that goes stale changes the rev)
        result["rev"] = hashlib.sha256(f"{result.get('rev')}|{result['status']}|{result.get('at')}".encode()).hexdigest()[:32]
        return result

    class Handler(http.server.BaseHTTPRequestHandler):
        server_version = "onion-scene/1"
        sys_version = ""

        def log_message(self, fmt, *args):  # quiet by default; the bench reads status codes, not logs
            if os.environ.get("ONION_SCENE_LOG"):
                sys.stderr.write("scene-server: " + (fmt % args) + "\n")

        def parse_request(self):
            if not super().parse_request():
                return False
            if self.request_version == "HTTP/0.9":   # HTTP/0.9 has no headers, so the CSP could not travel: refused
                self.send_error(400, "HTTP/0.9 is not served")
                return False
            if self.command not in ("GET", "HEAD"):
                self._send(405, b'{"error":"read only: GET or HEAD"}', "application/json", extra={"Allow": "GET, HEAD"})
                return False
            if self.headers.get("Host", "") not in allowed_hosts:
                self._send(403, b'{"error":"open the loopback address printed by the server"}', "application/json")
                return False
            return True

        def send_error(self, code, message=None, explain=None):
            # the stdlib errors (400 bad request line, 414, 431, 505) leave from parse_request and handle_one_request
            # before _send and the Host check; they go out through _send too, so every response carries the CSP
            # (protocol_version stays HTTP/1.0: one request per connection, so an unread body never desyncs the next one)
            self.log_error("code %d, message %s", code, message)
            short = self.responses.get(code, ("error",))[0]
            self._send(code, json.dumps({"error": short}).encode("utf-8"), "application/json", extra={"Connection": "close"})

        def _send(self, code, body, ctype, extra=None):
            if self.request_version == "HTTP/0.9":   # an HTTP/0.9 reply has no headers: answer in HTTP/1.0 so they go out
                self.request_version = "HTTP/1.0"
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Content-Security-Policy", CSP)
            for k, v in (extra or {}).items():
                self.send_header(k, v)
            self.end_headers()
            # a 505 leaves parse_request before self.command is set: the method comes from the request line then,
            # split on any whitespace like the library does (a tab or a leading blank still names HEAD); an empty line has none
            words = (getattr(self, "requestline", "") or "").split(None, 1)
            method = self.command or (words[0] if words else "")
            if method != "HEAD":
                self.wfile.write(body)

        def do_HEAD(self):
            self.do_GET()

        def do_GET(self):
            url = urllib.parse.urlsplit(self.path)
            if url.path in STATIC:
                name, ctype = STATIC[url.path]
                with open(os.path.join(VIEWER, name), "rb") as fh:
                    return self._send(200, fh.read(), ctype)
            if url.path == "/api/scene":
                return self._send(200, scene_json, "application/json; charset=utf-8")
            if url.path == "/api/state":
                payload = state_payload()
                rev = urllib.parse.parse_qs(url.query).get("rev", [""])[0]
                if rev and rev == payload["rev"]:
                    payload = {"same": True, "rev": payload["rev"], "status": payload["status"], "age_s": payload.get("age_s")}
                return self._send(200, json.dumps(payload, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8")
            return self._send(404, b'{"error":"not found"}', "application/json")

    return Handler


def main(argv):
    scene_path, tsv, port, demo = None, None, 4180, False
    it = iter(argv)
    try:
        for a in it:
            if a == "--scene":
                scene_path = next(it)
            elif a == "--tsv":
                tsv = next(it)
            elif a == "--port":
                port = int(next(it))
            elif a == "--demo":
                demo = True
            else:
                raise ValueError(a)
    except (StopIteration, ValueError):
        print(__doc__, file=sys.stderr)
        return 2
    if demo:
        scene_path = scene_path or os.path.join(HERE, "demo", "scene.demo.yaml")
        tsv = tsv or os.path.join(HERE, "demo", "pulse-latest.demo.tsv")
    if not scene_path:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        scene = scene_lint.load_yaml(scene_path)
        with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
            defects = scene_lint.lint(scene, json.load(fh))
    except Exception as exc:
        print(f"scene-server: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if defects:
        for c, p, m in defects:
            print(f"scene-lint: {c} {p}: {m}", file=sys.stderr)
        print("scene-server: the scene has defects; fix them before serving", file=sys.stderr)
        return 1
    tsv = tsv or adapter_baton_pulse.default_tsv()
    httpd = http.server.ThreadingHTTPServer((BIND, port), http.server.BaseHTTPRequestHandler)
    # --port 0 lets the OS pick (the bench uses it); the Host allowlist must name the port actually bound
    httpd.RequestHandlerClass = make_handler(scene, tsv, httpd.server_address[1])
    print(f"scene-server: http://{BIND}:{httpd.server_address[1]}/ (read only; snapshot {tsv})", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
