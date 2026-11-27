import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import discovery
import transcript as tr

SID = "95b2ccb3-87ef-4600-89bd-4b4017992eba"


class DiscoveryTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.home, self.repo = base / "home", base / "my.repo"
        (self.repo / ".claude" / "beacons").mkdir(parents=True)
        proj = self.home / ".claude" / "projects" / discovery.re.sub(r"[^A-Za-z0-9]", "-", str(self.repo))
        proj.mkdir(parents=True)
        self.tpath = proj / f"{SID}.jsonl"
        self.tpath.write_text("")

    def tearDown(self):
        self.tmp.cleanup()

    def beacon(self, sid, pid):
        (self.repo / ".claude" / "beacons" / f"{sid}.beacon").write_text(
            f"session_id: {sid}\nbranch: master\nworktree: {self.repo}\nrefreshed_at: 1\nowner_pid: {pid}\n")

    def test_scan_only_live_pids_and_finds_transcript(self):
        self.beacon(SID, os.getpid())
        dead = subprocess.Popen([sys.executable, "-c", "pass"]); dead.wait()
        self.beacon("deadbeef-0000-0000-0000-000000000000", dead.pid)
        self.beacon("../../etc", os.getpid())
        found = discovery.scan(self.repo, self.home)
        self.assertEqual([f["session_id"] for f in found], [SID])
        self.assertEqual(found[0]["transcript_path"], str(self.tpath))

    def test_no_beacon_dir(self):
        self.assertEqual(discovery.scan(Path(self.tmp.name) / "nada", self.home), [])

    def test_phase_from_transcript(self):
        rows = [{"type": "user", "timestamp": "2026-11-27T15:00:00Z", "message": {"content": "faz X"}}]
        self.tpath.write_text("".join(json.dumps(r) + "\n" for r in rows))
        r = tr.TranscriptReader(self.tpath); r.refresh()
        self.assertEqual(r.digest.phase, "working")
        with open(self.tpath, "a") as f:
            f.write(json.dumps({"type": "assistant", "timestamp": "2026-11-27T15:00:05Z",
                                "message": {"content": [{"type": "text", "text": "feito"}]}}) + "\n")
            f.write(json.dumps({"type": "system", "subtype": "turn_duration", "timestamp": "2026-11-27T15:00:06Z"}) + "\n")
        r.refresh()
        self.assertEqual(r.digest.phase, "idle")
        self.assertEqual(r.digest.phase_ts, tr.parse_ts("2026-11-27T15:00:06Z"))


if __name__ == "__main__":
    unittest.main()
