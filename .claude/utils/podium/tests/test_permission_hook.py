"""O hook do PermissionRequest esperando a página (processo real, spool real)."""
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR
import podium_hook
import spool

HOOK = PODIUM_DIR / "podium_hook.py"
REQ = {"session_id": "s1", "hook_event_name": "PermissionRequest", "tool_name": "Bash",
       "tool_input": {"command": "date > a.txt", "description": "grava a data"}}


class PermissionHookTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.state = Path(self.tmp.name)
        (self.state / "responses").mkdir()
        (self.state / "server.json").write_text(json.dumps({"pid": os.getpid(), "port": 1}))

    def tearDown(self):
        self.tmp.cleanup()

    def start(self, payload=REQ):
        p = subprocess.Popen([sys.executable, "-I", str(HOOK), "--state-dir", str(self.state), "PermissionRequest"],
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        p.stdin.write(json.dumps(payload)); p.stdin.close()
        return p

    def request_id(self):
        for _ in range(50):
            recs = spool.read_from(self.state, 0)[0]
            if recs:
                return recs[-1]["request_id"]
            time.sleep(0.05)
        self.fail("o hook não gravou o pedido")

    def answer(self, rid, obj):
        tmp = self.state / "responses" / f".{rid}.tmp"
        tmp.write_text(json.dumps(obj)); os.replace(tmp, self.state / "responses" / f"{rid}.json")

    def test_allow_from_page(self):
        p = self.start()
        self.answer(self.request_id(), {"behavior": "allow"})
        out = json.loads(p.stdout.read()); p.wait(10)
        self.assertEqual(out, {"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": {"behavior": "allow"}}})
        self.assertEqual(list((self.state / "responses").iterdir()), [], "a resposta é consumida")

    def test_deny_with_message(self):
        p = self.start()
        self.answer(self.request_id(), {"behavior": "deny", "message": " use só leitura "})
        out = json.loads(p.stdout.read()); p.wait(10)
        self.assertEqual(out["hookSpecificOutput"]["decision"], {"behavior": "deny", "message": "use só leitura"})

    def test_answered_in_tmux_exits_without_deciding(self):
        p = self.start()
        self.request_id()
        spool.append(self.state, {"event": "PermissionRequest", "ts": 1, "data": {"session_id": "s1", "tool_name": "Read"}})
        spool.append(self.state, {"event": "PostToolUse", "ts": 2, "data": {"session_id": "s1", "tool_name": "Read", "tool_input": {}}})
        spool.append(self.state, {"event": "PostToolUse", "ts": 3, "data": {"session_id": "s2", **{k: REQ[k] for k in ("tool_name", "tool_input")}}})
        time.sleep(1.2)
        self.assertIsNone(p.poll(), "outra ferramenta, outro pedido ou outra sessão não encerram a espera")
        spool.append(self.state, {"event": "PostToolUse", "ts": 4, "data": {"session_id": "s1", **{k: REQ[k] for k in ("tool_name", "tool_input")}}})
        self.assertEqual(p.stdout.read(), ""); self.assertEqual(p.wait(10), 0)

    def test_stop_ends_wait(self):
        p = self.start()
        self.request_id()
        spool.append(self.state, {"event": "Stop", "ts": 2, "data": {"session_id": "s1"}})
        self.assertEqual(p.stdout.read(), ""); self.assertEqual(p.wait(10), 0)

    def test_question_does_not_wait(self):
        t = time.time()
        p = self.start({**REQ, "tool_name": "AskUserQuestion", "tool_input": {"questions": []}})
        self.assertEqual(p.stdout.read(), ""); p.wait(10)
        self.assertLess(time.time() - t, 2)
        self.assertIn("request_id", spool.read_from(self.state, 0)[0][-1])

    def test_no_server_means_no_wait(self):
        (self.state / "server.json").unlink()
        t = time.time(); p = self.start()
        self.assertEqual(p.stdout.read(), ""); p.wait(10)
        self.assertLess(time.time() - t, 3)
        self.assertEqual(len(spool.read_from(self.state, 0)[0]), 1, "o pedido é registrado mesmo assim")
        dead = subprocess.Popen([sys.executable, "-c", "pass"]); dead.wait()
        (self.state / "server.json").write_text(json.dumps({"pid": dead.pid}))
        self.assertFalse(podium_hook.server_alive(self.state))
        (self.state / "server.json").write_text("{quebrado")
        self.assertFalse(podium_hook.server_alive(self.state))

    def test_server_dies_mid_wait(self):
        old = podium_hook.SERVER_CHECK_S
        podium_hook.SERVER_CHECK_S = 0.2
        try:
            spool.append(self.state, {"event": "x", "ts": 0, "data": {}})
            (self.state / "server.json").unlink()
            t = time.time()
            self.assertIsNone(podium_hook.wait_decision(self.state, {"request_id": "r9", "data": REQ}, wait_s=30, poll_s=0.05))
            self.assertLess(time.time() - t, 2)
        finally:
            podium_hook.SERVER_CHECK_S = old

    def test_timeout_returns_none_and_bad_answer_is_ignored(self):
        spool.append(self.state, {"event": "x", "ts": 0, "data": {}})
        rec = {"request_id": "r1", "data": REQ}
        self.assertIsNone(podium_hook.wait_decision(self.state, rec, wait_s=0.3, poll_s=0.05))
        self.answer("r1", {"behavior": "talvez"})
        self.assertIsNone(podium_hook.wait_decision(self.state, rec, wait_s=1, poll_s=0.05))


if __name__ == "__main__":
    unittest.main()
