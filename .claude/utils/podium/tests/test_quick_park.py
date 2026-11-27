import json
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import actions
import quick
import state as st
from runner import RunnerError
from store import Store

SID = "bbbb1111-2222-3333-4444-555566667777"


class MiniApp:
    def __init__(self, d):
        self.state_dir = Path(d); self.store = Store(self.state_dir); self.runner = None
    def update_session(self, sid, fn):
        s = self.store.get_session(sid); fn(s); self.store.put_session(s); return s


class QuickTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.d = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_defaults_save_and_validation(self):
        self.assertEqual(quick.load(self.d), quick.DEFAULT)
        self.assertEqual(quick.save(self.d, ["  pode   seguir ", "pode seguir", "", "/engineer:work"]), ["pode seguir", "/engineer:work"])
        self.assertEqual(quick.load(self.d), ["pode seguir", "/engineer:work"])
        self.assertEqual((self.d / quick.NAME).stat().st_mode & 0o777, 0o600)
        for bad in ("x", [1], ["a"] * 0 + [str(i) for i in range(13)]):
            with self.assertRaises(ValueError):
                quick.save(self.d, bad)
        self.assertEqual(len(quick.save(self.d, ["x" * 500])[0]), quick.MAX_LEN)
        (self.d / quick.NAME).write_text("{quebrado")
        self.assertEqual(quick.load(self.d), quick.DEFAULT)


class ParkTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.app = MiniApp(self.tmp.name)

    def tearDown(self):
        self.app.store.close(); self.tmp.cleanup()

    def test_park_and_unpark_even_without_tmux(self):
        s = st.new_session(SID); s.update(state=st.WAITING_REPLY, slot=None, readonly=True)
        self.app.store.put_session(s)
        status, out = actions.dispatch(self.app, f"/api/sessions/{SID}/park", {})
        self.assertEqual((status, out["parked"]), (202, True))
        self.assertTrue(self.app.store.get_session(SID)["parked"])
        actions.dispatch(self.app, f"/api/sessions/{SID}/park", {"parked": False})
        self.assertFalse(self.app.store.get_session(SID)["parked"])
        s["state"] = st.ENDED; self.app.store.put_session(s)
        with self.assertRaises(RunnerError):
            actions.dispatch(self.app, f"/api/sessions/{SID}/park", {})


class ReopenSlotTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.app = MiniApp(self.tmp.name)
        class R:
            calls = []
            def live_slots(self): return {"migrar-auth"}
            def reopen(self, slot, sid): self.calls.append((slot, sid)); return {"slot": slot}
        self.app.runner = R()
        self.app.get_card = lambda sid: {"title": "Migrar auth"}

    def tearDown(self):
        self.app.store.close(); self.tmp.cleanup()

    def test_terminal_session_gets_a_slot_from_title(self):
        s = st.new_session(SID); s.update(state=st.ENDED, readonly=True, slot=None, discovered=True)
        self.app.store.put_session(s)
        status, out = actions.dispatch(self.app, f"/api/sessions/{SID}/reopen", {})
        self.assertEqual(out["slot"], "migrar-auth-2", "título em kebab-case, sem colidir com tmux vivo")
        status, out = actions.dispatch(self.app, f"/api/sessions/{SID}/reopen", {"name": "Ação Rápida!"})
        self.assertEqual(out["slot"], "acao-rapida")

    def test_concurrent_takeover_is_refused(self):
        import threading
        s = st.new_session(SID); s.update(state=st.ENDED, readonly=True, slot=None, discovered=True)
        self.app.store.put_session(s)
        gate = threading.Event()
        orig = self.app.runner.reopen
        self.app.runner.reopen = lambda slot, sid: (gate.wait(2), orig(slot, sid))[1]
        results = []
        def go():
            try:
                results.append(actions.dispatch(self.app, f"/api/sessions/{SID}/reopen", {})[0])
            except RunnerError as e:
                results.append(str(e))
        t1 = threading.Thread(target=go); t1.start()
        time.sleep(0.2)
        go()  # segundo clique enquanto o primeiro ainda reabre
        gate.set(); t1.join()
        self.assertEqual(sum(1 for r in results if r == 202), 1, results)
        self.assertTrue(any("já está sendo aberta" in str(r) for r in results))

    def test_still_open_in_terminal_explains(self):
        s = st.new_session(SID); s.update(state=st.WAITING_REPLY, readonly=True, discovered=True)
        self.app.store.put_session(s)
        with self.assertRaises(RunnerError) as cm:
            actions.dispatch(self.app, f"/api/sessions/{SID}/reopen", {})
        self.assertIn("/exit", str(cm.exception))


if __name__ == "__main__":
    unittest.main()
