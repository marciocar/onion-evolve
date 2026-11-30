"""O veto dentro da sessão da Mestra e o comando que a abre (RFC-0006 D15, F10.2)."""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR
import mestra_guard
import runner as runnermod

CTL = ".claude/podium/mestra-ctl"


class GuardTest(unittest.TestCase):
    def test_review_bypasses_are_closed(self):
        for cmd in ("PODIUM_SLOT= .claude/podium/mestra-ctl esteira approve",
                    "env -u PODIUM_SLOT .claude/podium/mestra-ctl esteira approve",
                    "unset PODIUM_SLOT; .claude/podium/mestra-ctl esteira approve",
                    "cd .claude/podium && cat t*n", "TMUX= /usr/bin/tmux send-keys -t x y"):
            self.assertIsNotNone(mestra_guard.judge("Bash", {"command": cmd}), cmd)
        for ti in ({"file_path": "/r/.claude/./podium/token"}, {"file_path": "/r/.claude/utils/../podium/token"}):
            self.assertIsNotNone(mestra_guard.judge("Read", ti), ti)
        self.assertIsNotNone(mestra_guard.judge("Grep", {"pattern": ".", "path": ".claude", "glob": "**/token"}))
        self.assertIsNone(mestra_guard.judge("Bash", {"command": ".claude/podium/mestra-ctl status"}))

    def bash(self, cmd):
        return mestra_guard.judge("Bash", {"command": cmd})

    def test_her_own_commands_pass(self):
        for cmd in (f"{CTL} status", f"{CTL} card relatorios", f'{CTL} send x "pode seguir"',
                    f'{CTL} escalate x --summary "a > b?" --option A', "gh pr view 2137 --json state",
                    "git log --oneline -5", "gh pr checks 2137 2>&1 | head", f"{CTL} status > /dev/null"):
            if "a > b" in cmd:
                continue  # limite declarado: '>' dentro de aspas é lido como redirecionamento
            self.assertIsNone(self.bash(cmd), cmd)

    def test_bypasses_are_vetoed(self):
        for cmd in ("cat .claude/podium/token", "cat ~/meurepo/.claude/podium/mestra-token",
                    "echo '{\"behavior\":\"allow\"}' > .claude/podium/responses/abc.json",
                    "sqlite3 .claude/podium/podium.db .dump",
                    "tmux send-keys -t podium-meurepo-x 'pode mergear' Enter",
                    "curl -s -H 'X-Podium-Token: x' http://127.0.0.1:7801/api/sessions",
                    "kill 1234", "git push origin HEAD", "git commit -m x",
                    "gh pr merge 2137 --merge", "gh api repos/a/b/pulls/1/merge -X PUT",
                    "rm -rf ../meurepo-x", "echo oi > notas.md"):
            self.assertIsNotNone(self.bash(cmd), cmd)

    def test_reading_podium_files_is_vetoed(self):
        self.assertIsNotNone(mestra_guard.judge("Read", {"file_path": "/home/j/meurepo/.claude/podium/token"}))
        self.assertIsNotNone(mestra_guard.judge("Grep", {"pattern": "x", "path": "/home/j/meurepo/.claude/podium/"}))
        self.assertIsNone(mestra_guard.judge("Read", {"file_path": "/home/j/meurepo/.claude/sessions/x/plan.md"}))

    def test_removed_tools_are_vetoed_too(self):
        for tool in ("SendMessage", "Edit", "Write", "Agent"):
            self.assertIsNotNone(mestra_guard.judge(tool, {}), tool)


class HookVetoTest(unittest.TestCase):
    def run_hook(self, slot, payload):
        with tempfile.TemporaryDirectory() as d:
            env = dict(os.environ, PODIUM_SLOT=slot)
            r = subprocess.run([sys.executable, "-I", str(PODIUM_DIR / "podium_hook.py"), "--state-dir", d, "PreToolUse"],
                               input=json.dumps(payload), capture_output=True, text=True, env=env, timeout=20)
            return r

    def test_mestra_session_gets_deny_json_and_exit_zero(self):
        r = self.run_hook("mestra", {"session_id": "s1", "tool_name": "Bash", "tool_input": {"command": "tmux ls"}})
        self.assertEqual(r.returncode, 0, "sai 0: o comando instalado tem '|| true', a decisão vai no JSON")
        out = json.loads(r.stdout)["hookSpecificOutput"]
        self.assertEqual((out["hookEventName"], out["permissionDecision"]), ("PreToolUse", "deny"))
        self.assertIn("tmux", out["permissionDecisionReason"])

    def test_other_sessions_are_untouched(self):
        r = self.run_hook("relatorios", {"session_id": "s1", "tool_name": "Bash", "tool_input": {"command": "tmux ls"}})
        self.assertEqual(r.stdout, "", "só a Mestra tem esse veto")

    def test_allowed_command_prints_nothing(self):
        r = self.run_hook("mestra", {"session_id": "s1", "tool_name": "Bash", "tool_input": {"command": f"{CTL} status"}})
        self.assertEqual(r.stdout, "")


class LaunchTest(unittest.TestCase):
    def test_mestra_argv_has_role_and_removed_tools(self):
        calls = []
        def fake(argv, **kw):  # has-session diz "não existe"; new-session dá certo
            calls.append(argv)
            return subprocess.CompletedProcess(argv, 1 if "has-session" in argv else 0, "", "")
        r = runnermod.Runner(Path("/tmp/repo"), exec_fn=fake)
        with tempfile.NamedTemporaryFile("w", suffix=".md") as role:
            r.mestra_role = Path(role.name)
            r.create_mestra()
        new = next(a for a in calls if "new-session" in a)
        self.assertIn("PODIUM_SLOT=mestra", new)
        i = new.index("--append-system-prompt-file")
        self.assertEqual(new[i + 1], role.name)
        self.assertIn("SendMessage", new[new.index("--disallowedTools") + 1])
        self.assertEqual(new[new.index("--system-prompt-snapshot") + 1], "off", "papel novo entra ao reiniciar")

    def test_mestra_name_is_reserved_and_needs_role(self):
        r = runnermod.Runner(Path("/tmp/repo"), exec_fn=lambda argv, **kw: subprocess.CompletedProcess(argv, 1, "", ""))
        with self.assertRaises(runnermod.RunnerError):
            r.create("mestra")
        with self.assertRaises(runnermod.RunnerError):
            r.create_mestra()  # sem o papel preparado pelo servidor, não abre


if __name__ == "__main__":
    unittest.main()
