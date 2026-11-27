import json
import tempfile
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


if __name__ == "__main__":
    unittest.main()
