"""Reiniciar: /exit, espera o tmux fechar e reabre com --resume (para carregar hooks e settings novos)."""
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import actions
import state as st
from runner import RunnerError
from store import Store

SID = "dddd1111-2222-3333-4444-555566667777"


class FakeRunner:
    def __init__(self, closes=True):
        self.calls, self.alive, self.closes = [], True, closes
    def end(self, slot):
        self.calls.append(("end", slot))
        if self.closes: self.alive = False
    def exists(self, slot): return self.alive
    def reopen(self, slot, sid): self.calls.append(("reopen", slot, sid)); return {"slot": slot, "tmux": "podium-x-" + slot}


class App:
    def __init__(self, d, runner):
        self.store, self.runner = Store(Path(d)), runner
        self.card = {"title": "x"}
    def update_session(self, sid, fn):
        s = self.store.get_session(sid); fn(s); self.store.put_session(s); return s
    def get_card(self, sid): return self.card


class RestartTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def app(self, state=st.WAITING_REPLY, runner=None, **extra):
        a = App(self.tmp.name, runner or FakeRunner())
        self.addCleanup(a.store.close)
        s = st.new_session(SID); s.update(state=state, slot="erro-tag", readonly=False, **extra)
        a.store.put_session(s)
        return a

    def test_exits_then_resumes_same_conversation(self):
        a = self.app()
        status, out = actions.dispatch(a, f"/api/sessions/{SID}/restart", {})
        self.assertEqual(a.runner.calls, [("end", "erro-tag"), ("reopen", "erro-tag", SID)])
        self.assertEqual(out["slot"], "erro-tag")
        self.assertEqual(a.store.get_session(SID)["ended_reason"], "reiniciada pelo Pódio")

    def test_refuses_while_working(self):
        a = self.app(st.WORKING)
        with self.assertRaises(RunnerError):
            actions.dispatch(a, f"/api/sessions/{SID}/restart", {})
        self.assertEqual(a.runner.calls, [], "nada foi enviado à sessão")

    def test_refuses_with_background_task(self):
        a = self.app()
        a.card = {"title": "x", "background": [{"name": "Bash", "summary": "acompanha a pipeline"}]}
        with self.assertRaises(RunnerError) as cm:
            actions.dispatch(a, f"/api/sessions/{SID}/restart", {})
        self.assertIn("segundo plano", str(cm.exception))
        self.assertEqual(a.runner.calls, [])

    def test_does_not_reopen_if_it_never_closed(self):
        actions.RESTART_WAIT_S, old = 0.3, actions.RESTART_WAIT_S
        self.addCleanup(setattr, actions, "RESTART_WAIT_S", old)
        a = self.app(runner=FakeRunner(closes=False))
        with self.assertRaises(RunnerError):
            actions.dispatch(a, f"/api/sessions/{SID}/restart", {})
        self.assertEqual(a.runner.calls, [("end", "erro-tag")], "sem reabrir por cima de uma sessão viva")


if __name__ == "__main__":
    unittest.main()
