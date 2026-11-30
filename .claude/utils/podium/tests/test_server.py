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
import state as st

SID = "0cb3cc4b-1111-2222-3333-444455556666"


class FakeRunner:
    """Registra as chamadas; os testes do servidor nunca encostam no tmux."""
    def __init__(self):
        self.calls = []
        self.live = {"lab"}

    def tmux_name(self, slot): return "podium-repo-" + slot
    def attach_hint(self, slot): return "tmux attach -t " + self.tmux_name(slot)
    def attach_hint_windows(self, slot): return "wsl -d Ubuntu " + self.attach_hint(slot)
    def pane(self, slot, lines=200): return "❯ painel de " + slot
    def live_slots(self): return set(self.live)
    def focus_out(self, slot): self.calls.append(("focus_out", slot))
    def type_text(self, slot, text): self.calls.append(("type", slot, text))
    def interrupt(self, slot): self.calls.append(("esc", slot))
    def end(self, slot): self.calls.append(("end", slot))
    def kill(self, slot): self.calls.append(("kill", slot))
    def reopen(self, slot, sid): self.calls.append(("reopen", slot, sid)); return {"slot": slot}
    def wait_ready(self, slot, timeout=30): return True

    def create(self, name, worktree=False):
        import runner
        slot = runner.Runner.check_slot(name)
        self.calls.append(("create", slot, worktree))
        return {"slot": slot, "tmux": self.tmux_name(slot), "worktree": None, "branch": None}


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
        cls.runner = FakeRunner()
        cls.app, cls.httpd, cls.url = server.start(cls.state, cls.repo, port=0, on_effect=cls.effects.append,
                                                   runner=cls.runner)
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
        data = body if isinstance(body, bytes) else (body.encode() if body else b"")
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
        self.assertEqual(ok[0], 409, "passou pelas guardas; o nome vazio é recusado pela ação")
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
        status, _, body = self.req("GET", f"/api/sessions/{SID}/history", self.auth())
        self.assertEqual(json.loads(body)["turns"][-1]["prompt"], "<script>alert(1)</script> faça X")
        origin0 = {"Origin": f"http://127.0.0.1:{self.port}"}
        self.assertEqual(self.req("POST", f"/api/sessions/{SID}/park", self.auth(origin0), body="{}")[0], 202)
        self.assertTrue(self.wait_for(lambda: json.loads(self.req("GET", "/api/sessions", self.auth())[2])["queue"] == []),
                        "estacionada sai da fila")
        self.req("POST", f"/api/sessions/{SID}/park", self.auth(origin0), body=json.dumps({"parked": False}))
        self.assertTrue(self.wait_for(lambda: json.loads(self.req("GET", "/api/sessions", self.auth())[2])["queue"] == [SID]))
        self.assertEqual(snap["sessions"][0]["title"], "Tarefa X")
        status, _, body = self.req("GET", f"/api/sessions/{SID}", self.auth())
        card = json.loads(body)
        self.assertEqual(card["first_prompt"]["text"], "<script>alert(1)</script> faça X",
                         "a API devolve o dado cru; quem escapa é a página")
        status, _, body = self.req("GET", f"/api/sessions/{SID}/pane", self.auth())
        self.assertEqual(json.loads(body)["text"], "❯ painel de lab")
        self.assertEqual(json.loads(body)["attach_windows"], "wsl -d Ubuntu tmux attach -t podium-repo-lab")

        # escrita: resposta digitada, entrega pendente até o UserPromptSubmit
        origin = {"Origin": f"http://127.0.0.1:{self.port}"}
        status, _, _ = self.req("POST", f"/api/sessions/{SID}/reply", self.auth(origin), body=json.dumps({"text": "segue"}))
        self.assertEqual(status, 202)
        self.assertIn(("type", "lab", "segue"), self.runner.calls)
        self.assertIsNotNone(self.app.get_card(SID)["pending_reply_ts"])
        spool.append(self.state, rec("UserPromptSubmit", time.time(), prompt="segue"))
        self.assertTrue(self.wait_for(lambda: self.app.get_card(SID)["pending_reply_ts"] is None))
        # linha com "!" roda no shell e não dispara UserPromptSubmit: sem marca de entrega pendente
        status, _, body = self.req("POST", f"/api/sessions/{SID}/reply", self.auth(origin), body=json.dumps({"text": "! gh pr merge 1"}))
        self.assertEqual((status, json.loads(body)["local"]), (202, True))
        self.assertIsNone(self.app.get_card(SID)["pending_reply_ts"])
        self.assertEqual(self.req("POST", f"/api/sessions/{SID}/interrupt", self.auth(origin), body="{}")[0], 202)
        self.assertIn(("esc", "lab"), self.runner.calls)
        self.assertTrue(self.wait_for(lambda: self.app.get_card(SID)["state"] == "waiting_reply"),
                        "Esc sem Stop: o debounce leva a sessão para a fila")
        self.assertEqual(self.req("POST", f"/api/sessions/{SID}/permission", self.auth(origin), body="{}")[0], 409,
                         "sem pedido pendente")
        self.assertEqual(self.req("POST", f"/api/sessions/{SID}/answer", self.auth(origin), body="{}")[0], 409)
        self.assertEqual(self.req("POST", f"/api/sessions/{SID}/reply", self.auth(origin), body="[1]")[0], 400)
        self.assertEqual(self.req("POST", f"/api/sessions/{SID}/reopen", self.auth(origin), body="{}")[0], 409,
                         "sessão aberta não reabre")
        status, _, body = self.req("POST", "/api/sessions", self.auth(origin), body=json.dumps({"name": "Nova-Coisa"}))
        self.assertEqual((status, json.loads(body)["slot"]), (201, "nova-coisa"))

        # o tmux some por fora: a sessão vira encerrada (tmux_gone) depois da carência
        self.runner.live = set()
        self.app._last_tmux_check = 0
        real = server.TMUX_GRACE_S
        server.TMUX_GRACE_S = 0
        try:
            self.assertTrue(self.wait_for(lambda: self.app.get_card(SID)["state"] == "ended"))
        finally:
            server.TMUX_GRACE_S = real
            self.runner.live = {"lab"}
        self.assertEqual(self.app.get_card(SID)["ended_reason"], "tmux_gone")
        status, _, _ = self.req("POST", f"/api/sessions/{SID}/reopen", self.auth(origin), body="{}")
        self.assertEqual(status, 202)
        self.assertIn(("reopen", "lab", SID), self.runner.calls)

    def test_actor_comes_from_the_token_not_a_header(self):
        # a Mestra não pode se passar pelo maestro: o ator vem da chave usada (RFC-0006 D15)
        o = {"Origin": f"http://127.0.0.1:{self.port}"}
        ghost = "/api/sessions/ffff0000-1111-2222-3333-444455556666/permission"
        mestra = {"X-Podium-Token": self.app.mestra_token, "X-Podium-Actor": "maestro", **o}
        status, _, body = self.req("POST", ghost, mestra, body=json.dumps({"decision": "allow"}))
        self.assertEqual(status, 409)
        self.assertIn("do maestro", json.loads(body)["error"], "com a chave dela, o cabeçalho 'maestro' não vale")
        status, _, body = self.req("POST", ghost, self.auth({"X-Podium-Actor": "mestra", **o}), body=json.dumps({"decision": "allow"}))
        self.assertIn("não encontrada", json.loads(body)["error"], "com a chave do maestro, segue o caminho do maestro")
        self.assertEqual(self.req("POST", "/api/mestra", mestra, body=json.dumps({"paused": True}))[0], 403,
                         "só o maestro pausa a Mestra")
        self.assertEqual(self.req("GET", "/api/mestra", {"X-Podium-Token": self.app.mestra_token})[0], 200, "ela lê")
        self.assertNotEqual(self.app.mestra_token, self.token)
        self.assertEqual((self.state / "mestra-token").stat().st_mode & 0o777, 0o600)

    def test_only_maestro_approves_the_batch(self):
        o = {"Origin": f"http://127.0.0.1:{self.port}"}
        mestra = {"X-Podium-Token": self.app.mestra_token, **o}
        for what in ("approve", "cancel", "delegate", "revoke", "advisory"):
            self.assertEqual(self.req("POST", f"/api/esteira/{what}", mestra, body="{}")[0], 403, what)
        self.assertEqual(self.req("POST", "/api/caderno/decide", mestra, body=json.dumps({"id": "L1", "what": "approve"}))[0], 403,
                         "só o maestro decide uma lição")
        status, _, body = self.req("POST", "/api/caderno/propose", mestra, body=json.dumps({"text": "t", "evidence": "e"}))
        self.assertEqual(status, 200, "a Mestra propõe")
        lid = json.loads(body)["id"]
        self.assertEqual(self.req("POST", "/api/caderno/decide", self.auth(o), body=json.dumps({"id": lid, "what": "approve"}))[0], 200)
        self.assertIn("## Caderno", self.app.mestra_role.read_text(), "aprovada entra no papel na hora")
        status, _, body = self.req("POST", "/api/propostas", mestra, body=json.dumps({"task_id": "86x", "title": "T", "why": "w"}))
        self.assertEqual(status, 200, "a Mestra propõe task")
        pid = json.loads(body)["id"]
        self.assertEqual(self.req("POST", f"/api/propostas/{pid}/open", mestra, body="{}")[0], 403, "abrir é do maestro")
        self.assertEqual(self.req("POST", f"/api/propostas/{pid}/dismiss", self.auth(o), body="{}")[0], 200)
        status, _, body = self.req("POST", "/api/esteira/approve", self.auth(o), body="{}")
        self.assertEqual(status, 409, "o maestro pode, mas não há lote")
        self.assertEqual(self.req("GET", "/api/esteira", {"X-Podium-Token": self.app.mestra_token})[0], 200)

    def test_note_only_wake_reaches_the_mestra(self):
        # medido em 2026-11-29: recado sem sessão nova (fechamento, ajudante terminou) não era entregue
        msid = "aaaa9999-1111-2222-3333-444455556666"
        with self.app.lock:
            self.app.cards[msid] = {"session_id": msid, "slot": "mestra", "state": "waiting_reply", "state_since": 1}
        try:
            self.app.waker.note("Fechamento do dia de teste.")
            self.runner.calls.clear()
            self.app._wake(time.time())
            typed = [c for c in self.runner.calls if c[0] == "type" and c[1] == "mestra"]
            self.assertTrue(typed and "Fechamento do dia de teste." in typed[0][2], self.runner.calls)
        finally:
            with self.app.lock:
                self.app.cards.pop(msid, None)

    def test_pending_reply_clears_when_the_box_is_empty(self):
        # mensagem entregue no meio do turno (sessão trabalhando) não tem UserPromptSubmit: a caixa vazia confirma
        sid = "bbbb9999-1111-2222-3333-444455556666"
        s = st.new_session(sid); s.update(state="waiting_reply", slot="lab", readonly=False, pending_reply_ts=time.time() - 60)
        self.app.store.put_session(s)
        self.runner.input_has_text = lambda slot: False
        try:
            self.app._last_box_check = 0
            self.app._confirm_by_box({sid: s}, time.time())
            self.assertIsNone(self.app.store.get_session(sid)["pending_reply_ts"])
        finally:
            del self.runner.input_has_text

    def test_commands_endpoint(self):
        self.assertEqual(self.req("GET", "/api/commands")[0], 401)
        status, _, body = self.req("GET", "/api/commands", self.auth())
        names = {c["name"] for c in json.loads(body)["commands"]}
        self.assertIn("compact", names)

    def test_upload_images_only(self):
        origin = self.auth({"Origin": f"http://127.0.0.1:{self.port}", "Content-Type": "image/png"})
        png = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
        status, _, body = self.req("POST", "/api/uploads", origin, body=png)
        self.assertEqual(status, 201)
        path = Path(json.loads(body)["path"])
        self.assertEqual(path.parent, self.state / "uploads")
        self.assertEqual(path.read_bytes(), png)
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        status, _, _ = self.req("POST", "/api/uploads", origin, body="<svg onload=alert(1)>")
        self.assertEqual(status, 415, "o Content-Type diz imagem, os bytes não")
        self.assertEqual(self.req("POST", "/api/uploads", self.auth(), body=png)[0], 403, "sem Origin")
        self.assertEqual(server.prune_uploads(self.state, time.time() + 8 * 24 * 3600), 1)

    def test_upload_pasted_text(self):
        # colar um log grande vira .txt (o POST da resposta recusa acima de 64 KB)
        origin = self.auth({"Origin": f"http://127.0.0.1:{self.port}", "Content-Type": "text/plain; charset=utf-8"})
        text = ("linha de log com acentuação — " * 20 + "\n") * 400
        status, _, body = self.req("POST", "/api/uploads", origin, body=text.encode())
        self.assertEqual(status, 201)
        path = Path(json.loads(body)["path"])
        self.assertEqual(path.suffix, ".txt")
        self.assertEqual(path.read_text(encoding="utf-8"), text)
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.req("POST", "/api/uploads", origin, body=b"abc\x00def")[0], 415, "NUL não é texto")
        self.assertEqual(self.req("POST", "/api/uploads", origin, body=b"\xff\xfe lixo")[0], 415, "não é UTF-8")

    def test_quick_and_history_endpoints(self):
        origin = self.auth({"Origin": f"http://127.0.0.1:{self.port}"})
        status, _, body = self.req("GET", "/api/quick", self.auth())
        self.assertEqual(json.loads(body)["items"][0], "pode seguir")
        status, _, body = self.req("POST", "/api/quick", origin, body=json.dumps({"items": ["ok", "/compact"]}))
        self.assertEqual((status, json.loads(body)["items"]), (200, ["ok", "/compact"]))
        self.assertEqual(self.req("POST", "/api/quick", origin, body=json.dumps({"items": "x"}))[0], 400)
        self.assertEqual(self.req("POST", "/api/quick", self.auth(), body="{}")[0], 403, "escrita exige Origin")
        self.assertEqual(self.req("GET", "/api/sessions/nao-existe-xx/history", self.auth())[0], 404)

    def test_restart_shows_every_stored_session(self):
        import state as st_
        from store import Store
        tmp = tempfile.TemporaryDirectory()
        try:
            sdir = Path(tmp.name)
            store = Store(sdir)
            for i in range(3):
                s = st_.new_session(f"aaaa000{i}-1111-2222-3333-444455556666")
                s.update(state=st_.WAITING_REPLY, state_since=100 + i, readonly=True, discovered=True)
                store.put_session(s)
            store.close()
            app, httpd, _ = server.start(sdir, self.repo, port=0, runner=FakeRunner())
            try:
                self.assertEqual(len(app.snapshot()["sessions"]), 3)
            finally:
                server.shutdown(app, httpd)
        finally:
            tmp.cleanup()

    def test_port_in_use_raises(self):
        with self.assertRaises(OSError):
            server.start(self.state, self.repo, port=self.port)


if __name__ == "__main__":
    unittest.main()
