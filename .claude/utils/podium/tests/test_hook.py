import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR
import spool

HOOK = PODIUM_DIR / "podium_hook.py"

# Formas medidas no spike (RFC-0006 §10.1), reescritas como dados sintéticos.
STOP = {"session_id": "s1", "transcript_path": "/x/s1.jsonl", "cwd": "/repo", "hook_event_name": "Stop",
        "stop_hook_active": False, "last_assistant_message": "Feito.", "background_tasks": []}
PERMISSION = {"session_id": "s1", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
              "tool_input": {"command": "date > a.txt", "description": "Write date"},
              "permission_suggestions": [{"type": "addDirectories", "directories": ["/repo"]}]}


def run_hook(state_dir, event, payload, env_extra=None, raw=None):
    env = dict(os.environ)
    env.pop("PODIUM_SLOT", None)
    env.update(env_extra or {})
    data = raw if raw is not None else json.dumps(payload)
    return subprocess.run(
        [sys.executable, "-I", str(HOOK), "--state-dir", str(state_dir), event],
        input=data, capture_output=True, text=True, env=env, timeout=20,
    )


class HookTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.state = Path(self.tmp.name) / "podium"

    def tearDown(self):
        self.tmp.cleanup()

    def records(self):
        return spool.read_from(self.state, 0)[0]

    def test_records_event_with_slot_and_no_stdout(self):
        r = run_hook(self.state, "Stop", STOP, {"PODIUM_SLOT": "auth"})
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stdout, "")
        (rec,) = self.records()
        self.assertEqual(rec["event"], "Stop")
        self.assertEqual(rec["slot"], "auth")
        self.assertEqual(rec["data"]["last_assistant_message"], "Feito.")
        self.assertEqual(rec["v"], 1)

    def test_creates_state_dir_private(self):
        run_hook(self.state, "Stop", STOP)
        self.assertEqual(self.state.stat().st_mode & 0o777, 0o700)

    def test_without_slot_records_none(self):
        run_hook(self.state, "PermissionRequest", PERMISSION)
        (rec,) = self.records()
        self.assertIsNone(rec["slot"])
        self.assertEqual(rec["data"]["tool_input"]["command"], "date > a.txt")

    def test_large_fields_are_trimmed(self):
        payload = {"hook_event_name": "PostToolUse", "tool_name": "Read",
                   "tool_input": {"file_path": "/a"}, "tool_response": {"content": "y" * 50_000}}
        run_hook(self.state, "PostToolUse", payload)
        (rec,) = self.records()
        self.assertEqual(rec["data"]["tool_input"], {"file_path": "/a"})
        resp = rec["data"]["tool_response"]
        self.assertTrue(resp["_truncated"])
        self.assertGreater(resp["_bytes"], 50_000)
        self.assertLessEqual(len(resp["_head"]), 2000)

    def test_invalid_stdin_still_records_and_exits_zero(self):
        r = run_hook(self.state, "Notification", None, raw="not json {")
        self.assertEqual(r.returncode, 0)
        (rec,) = self.records()
        self.assertEqual(rec["data"]["_unparsed"], "not json {")

    def test_bad_args_fail_open(self):
        r = subprocess.run([sys.executable, "-I", str(HOOK), "Stop"], input="{}",
                           capture_output=True, text=True, timeout=20)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stdout, "")

    def test_unwritable_state_fails_open_and_logs(self):
        self.state.mkdir(parents=True)
        os.chmod(self.state, 0o500)
        try:
            r = run_hook(self.state, "Stop", STOP)
            self.assertEqual(r.returncode, 0)
            self.assertEqual(r.stdout, "")
        finally:
            os.chmod(self.state, 0o700)

    def test_latency_is_low(self):
        times = []
        for _ in range(10):
            t = time.perf_counter()
            run_hook(self.state, "Stop", STOP)
            times.append(time.perf_counter() - t)
        times.sort()
        self.assertLess(times[len(times) // 2], 0.15, f"median {times[len(times) // 2]:.3f}s")


if __name__ == "__main__":
    unittest.main()
