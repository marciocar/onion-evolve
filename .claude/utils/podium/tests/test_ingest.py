import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import spool
import state as st
from ingest import Ingestor
from store import Store


def rec(event, ts, sid="s1", slot="auth", **data):
    return {"v": 1, "event": event, "ts": ts, "slot": slot, "data": {"session_id": sid, **data}}


class IngestTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.store = Store(self.dir)
        self.ing = Ingestor(self.store, self.dir)

    def tearDown(self):
        self.store.close()
        self.tmp.cleanup()

    def write(self, *records):
        for r in records:
            spool.append(self.dir, r)

    def test_turn_and_debounce_across_runs(self):
        self.write(rec("SessionStart", 1), rec("UserPromptSubmit", 2), rec("Stop", 3))
        changed, effects = self.ing.run_once(now=4)
        self.assertEqual(changed, {"s1"})
        self.assertEqual(self.store.get_session("s1")["state"], st.WORKING)
        self.assertEqual(effects, [])
        changed, effects = self.ing.run_once(now=7)
        self.assertEqual(changed, {"s1"}, "o tick promove sem registro novo")
        self.assertEqual(self.store.get_session("s1")["state"], st.WAITING_REPLY)
        self.assertEqual(effects, [("focus_out", "auth")])
        changed, effects = self.ing.run_once(now=20)
        self.assertEqual((changed, effects), (set(), []), "nada a fazer: idempotente")

    def test_out_of_order_records_are_sorted(self):
        self.write(rec("Stop", 3), rec("UserPromptSubmit", 2))
        self.ing.run_once(now=10)
        self.assertEqual(self.store.get_session("s1")["state"], st.WAITING_REPLY)

    def test_restart_mid_stream_gives_same_state(self):
        self.write(rec("SessionStart", 1), rec("UserPromptSubmit", 2))
        self.ing.run_once(now=2.5)
        self.store.close()
        self.store = Store(self.dir)
        self.ing = Ingestor(self.store, self.dir)
        self.write(rec("Stop", 3))
        self.ing.run_once(now=10)
        s = self.store.get_session("s1")
        self.assertEqual(s["state"], st.WAITING_REPLY)
        self.assertEqual(len(self.store.events_for("s1")), 3, "nenhum evento duplicado")

    def test_two_sessions_and_queue_order(self):
        self.write(rec("UserPromptSubmit", 1, sid="a", slot="a"), rec("UserPromptSubmit", 1, sid="b", slot="b"),
                   rec("Stop", 5, sid="b", slot="b"), rec("Stop", 6, sid="a", slot="a"))
        self.ing.run_once(now=20)
        waiting = sorted((s for s in self.store.list_sessions() if s["state"] in st.WAITING_STATES), key=st.queue_key)
        self.assertEqual([s["session_id"] for s in waiting], ["b", "a"])

    def test_reopen_releases_old_session_on_same_slot(self):
        self.write(rec("SessionStart", 1, sid="old", slot="auth"), rec("Stop", 2, sid="old", slot="auth"))
        self.ing.run_once(now=10)
        self.write(rec("SessionStart", 20, sid="new", slot="auth", source="resume"))
        self.ing.run_once(now=21)
        old = self.store.get_session("old")
        self.assertEqual(old["state"], st.ENDED)
        self.assertEqual(old["ended_reason"], "replaced")
        self.assertIsNone(old["slot"])
        self.assertEqual(self.store.get_session("new")["slot"], "auth")

    def test_record_without_session_id_is_ignored(self):
        self.write({"v": 1, "event": "Stop", "ts": 1, "slot": None, "data": {"_unparsed": "x"}})
        changed, _ = self.ing.run_once(now=5)
        self.assertEqual(changed, set())
        self.assertGreater(self.store.get_offset("spool"), 0, "o offset avança mesmo assim")

    def test_prune_events(self):
        self.write(rec("UserPromptSubmit", 1))
        self.ing.run_once(now=2)
        self.assertEqual(self.store.prune_events(now=1 + 8 * 24 * 3600), 1)


if __name__ == "__main__":
    unittest.main()
