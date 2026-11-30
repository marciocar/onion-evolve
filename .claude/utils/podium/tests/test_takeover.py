"""Trazer para o Pódio: encerra o claude do terminal (processo real chamado `claude`) e reabre."""
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import actions
import discovery
import state as st
from runner import RunnerError
from store import Store

SID = "cccc1111-2222-3333-4444-555566667777"


class FakeRunner:
    def __init__(self): self.calls = []
    def live_slots(self): return set()
    def reopen(self, slot, sid): self.calls.append((slot, sid)); return {"slot": slot, "tmux": "podium-x-" + slot}


class App:
    def __init__(self, d, repo):
        self.state_dir, self.repo = Path(d), Path(repo)
        self.store, self.runner = Store(self.state_dir), FakeRunner()
    def update_session(self, sid, fn):
        s = self.store.get_session(sid); fn(s); self.store.put_session(s); return s
    def get_card(self, sid): return {"title": "Erro TAG 0057"}


class TakeoverTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.repo = base / "meurepo"
        (self.repo / ".claude" / "beacons").mkdir(parents=True)
        self.fake = base / "bin" / "claude"
        self.fake.parent.mkdir()
        shutil.copy("/bin/sleep", self.fake)
        self.proc = subprocess.Popen([str(self.fake), "300"], cwd=self.repo, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(self._reap)  # vale mesmo se o resto do setUp falhar (o tearDown não rodaria)
        (self.repo / ".claude" / "beacons" / f"{SID}.beacon").write_text(
            f"session_id: {SID}\nworktree: {self.repo}\nowner_pid: {self.proc.pid}\n")
        self.home = Path.home()
        proj = self.home / ".claude" / "projects" / discovery.re.sub(r"[^A-Za-z0-9]", "-", str(self.repo))
        proj.mkdir(parents=True, exist_ok=True)
        self.proj = proj
        (proj / f"{SID}.jsonl").write_text("")
        (base / "state").mkdir()
        self.app = App(base / "state", self.repo)

    def _reap(self):
        if self.proc.poll() is None:
            self.proc.kill()
        self.proc.wait()

    def tearDown(self):
        shutil.rmtree(self.proj, ignore_errors=True)
        self.app.store.close(); self.tmp.cleanup()

    def put(self, state):
        s = st.new_session(SID); s.update(state=state, readonly=True, slot=None, discovered=True)
        self.app.store.put_session(s)

    def test_takes_over_idle_terminal_session(self):
        self.put(st.WAITING_REPLY)
        self.assertTrue(discovery.is_claude_of(self.proc.pid, self.repo))
        status, out = actions.dispatch(self.app, f"/api/sessions/{SID}/takeover", {})
        self.assertEqual(self.proc.wait(5), -15, "encerrado com SIGTERM")
        self.assertEqual(out["slot"], "erro-tag-0057")
        self.assertEqual(self.app.runner.calls, [("erro-tag-0057", SID)])

    def test_refuses_with_background_task(self):
        self.put(st.WAITING_REPLY)
        self.app.get_card = lambda sid: {"title": "x", "background": [{"name": "Bash", "summary": "aws codepipeline …"}]}
        with self.assertRaises(RunnerError) as cm:
            actions.dispatch(self.app, f"/api/sessions/{SID}/takeover", {})
        self.assertIn("segundo plano", str(cm.exception))
        self.assertIsNone(self.proc.poll(), "nada foi encerrado")

    def test_refuses_while_working(self):
        self.put(st.WORKING)
        with self.assertRaises(RunnerError):
            actions.dispatch(self.app, f"/api/sessions/{SID}/takeover", {})
        self.assertIsNone(self.proc.poll(), "nada foi encerrado")

    def test_refuses_foreign_process(self):
        other = subprocess.Popen(["sleep", "300"], cwd=self.repo, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)  # comm "sleep", não "claude"
        try:
            (self.repo / ".claude" / "beacons" / f"{SID}.beacon").write_text(
                f"session_id: {SID}\nworktree: {self.repo}\nowner_pid: {other.pid}\n")
            self.put(st.WAITING_REPLY)
            with self.assertRaises(RunnerError):
                actions.dispatch(self.app, f"/api/sessions/{SID}/takeover", {})
            self.assertIsNone(other.poll(), "processo alheio intacto")
        finally:
            other.kill(); other.wait()


if __name__ == "__main__":
    unittest.main()
