import http.client
import json
import socket
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import server
import spool

SID = "0cb3cc4b-1111-2222-3333-444455556666"


def rec(event, ts, **data):
    return {"v": 1, "event": event, "ts": ts, "slot": "lab", "data": {"session_id": SID, **data}}


class ServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        base = Path(cls.tmp.name)
        cls.repo = base / "repo"
        cls.repo.mkdir()
        subprocess.run(["git", "init", "-q", str(cls.repo)], check=True)
        cls.state = base / "state"
        cls.state.mkdir(mode=0o700)
        cls.transcript = base / "t.jsonl"
        cls.transcript.write_text(json.dumps({"type": "user", "timestamp": "2026-11-27T10:00:00Z",
                                              "message": {"content": "<script>alert(1)</script> faça X"}}) + "\n"
                                  + json.dumps({"type": "ai-title", "aiTitle": "Tarefa X"}) + "\n")
        cls.effects = []
        cls.app, cls.httpd, cls.url = server.start(cls.state, cls.repo, port=0, on_effect=cls.effects.append)
        cls.port = cls.app.port
        cls.token = cls.app.token

    @classmethod
    def tearDownClass(cls):
        server.shutdown(cls.app, cls.httpd)
        cls.tmp.cleanup()

    def req(self, method, path, headers=None, body=None, host=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        c.putrequest(method, path, skip_host=True)
        c.putheader("Host", host or f"127.0.0.1:{self.port}")
        for k, v in (headers or {}).items():
            c.putheader(k, v)
        data = body.encode() if body else b""
        c.putheader("Content-Length", str(len(data)))
        c.endheaders(data)
        r = c.getresponse()
        out = (r.status, dict(r.getheaders()), r.read())
        c.close()
        return out

    def auth(self, extra=None):
        return {"X-Podium-Token": self.token, **(extra or {})}

    def wait_for(self, pred, timeout=5):
        end = time.time() + timeout
        while time.time() < end:
            if pred():
                return True
            time.sleep(0.1)
        return False

    # --- segurança ---------------------------------------------------------------------------
    def test_token_file_private_and_reused(self):
        path = self.state / server.TOKEN_NAME
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertEqual(server.load_or_create_token(self.state), self.token)
        self.assertIn(f"#t={self.token}", self.url, "token no fragmento, não na query")

    def test_api_requires_token(self):
        self.assertEqual(self.req("GET", "/api/sessions")[0], 401)
        self.assertEqual(self.req("GET", "/api/sessions", {"X-Podium-Token": "x" * 43})[0], 401)
        self.assertEqual(self.req("GET", "/api/sessions", self.auth())[0], 200)
        self.assertEqual(self.req("GET", f"/api/events?t={'y' * 43}")[0], 401)

    def test_wrong_host_is_rejected_everywhere(self):
        for path in ("/", "/api/sessions", "/static/index.html"):
            self.assertEqual(self.req("GET", path, self.auth(), host=f"evil.example:{self.port}")[0], 403, path)
        self.assertEqual(self.req("GET", "/", host="127.0.0.1:1")[0], 403)
        self.assertEqual(self.req("GET", "/", host=f"localhost:{self.port}")[0], 200)

    def test_write_requires_same_origin(self):
        self.assertEqual(self.req("POST", "/api/sessions", self.auth(), body="{}")[0], 403, "sem Origin")
        self.assertEqual(self.req("POST", "/api/sessions", self.auth({"Origin": "http://evil.example"}), body="{}")[0], 403)
        ok = self.req("POST", "/api/sessions", self.auth({"Origin": f"http://localhost:{self.port}"}), body="{}")
        self.assertEqual(ok[0], 501, "passou pelas guardas; a ação chega na fase 6")
        self.assertEqual(self.req("GET", "/api/sessions", self.auth({"Origin": "http://evil.example"}))[0], 403)

    def test_static_path_traversal(self):
        for path in ("/static/../server.py", "/static/..%2fserver.py", "/static/%2e%2e/server.py",
                     "/static/../../../../etc/passwd", "/static/"):
            self.assertEqual(self.req("GET", path)[0], 404, path)

    def test_security_headers(self):
        status, headers, _ = self.req("GET", "/api/sessions", self.auth())
        self.assertEqual(status, 200)
        self.assertIn("default-src 'self'", headers["Content-Security-Policy"])
        self.assertEqual(headers["X-Content-Type-Options"], "nosniff")
        self.assertEqual(headers["Referrer-Policy"], "no-referrer")
        self.assertEqual(headers["Cache-Control"], "no-store")
        self.assertEqual(headers["Server"].strip(), "Podium")

    def test_bad_session_id(self):
        self.assertEqual(self.req("GET", "/api/sessions/..%2f..", self.auth())[0], 404)
        self.assertEqual(self.req("GET", "/api/sessions/nope-nope-nope", self.auth())[0], 404)

    # --- funcionamento ------------------------------------------------------------------------
    def test_flow_spool_to_card_and_sse(self):
        sock = socket.create_connection(("127.0.0.1", self.port), timeout=10)
        sock.sendall(f"GET /api/events?t={self.token} HTTP/1.1\r\nHost: 127.0.0.1:{self.port}\r\n\r\n".encode())
        buf = b""
        while b"event: snapshot" not in buf:
            buf += sock.recv(65536)
        now = time.time()
        spool.append(self.state, rec("SessionStart", now - 10, transcript_path=str(self.transcript), cwd=str(self.repo)))
        spool.append(self.state, rec("UserPromptSubmit", now - 9))
        spool.append(self.state, rec("Stop", now - 8, last_assistant_message="Feito X."))
        self.assertTrue(self.wait_for(lambda: (self.app.get_card(SID) or {}).get("state") == "waiting_reply"))
        while b"waiting_reply" not in buf:
            buf += sock.recv(65536)
        sock.close()
        self.assertIn(b"event: session", buf)
        self.assertIn(("focus_out", "lab"), self.effects)

        status, _, body = self.req("GET", "/api/sessions", self.auth())
        snap = json.loads(body)
        self.assertEqual(snap["queue"], [SID])
        self.assertEqual(snap["sessions"][0]["title"], "Tarefa X")
        status, _, body = self.req("GET", f"/api/sessions/{SID}", self.auth())
        card = json.loads(body)
        self.assertEqual(card["first_prompt"]["text"], "<script>alert(1)</script> faça X",
                         "a API devolve o dado cru; quem escapa é a página")
        self.assertEqual(self.req("GET", f"/api/sessions/{SID}/pane", self.auth())[0], 501)

    def test_commands_endpoint(self):
        self.assertEqual(self.req("GET", "/api/commands")[0], 401)
        status, _, body = self.req("GET", "/api/commands", self.auth())
        names = {c["name"] for c in json.loads(body)["commands"]}
        self.assertIn("compact", names)

    def test_port_in_use_raises(self):
        with self.assertRaises(OSError):
            server.start(self.state, self.repo, port=self.port)


if __name__ == "__main__":
    unittest.main()
