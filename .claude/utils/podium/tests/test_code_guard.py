"""Guarda do código do Pódio nas sessões atendidas: lê, mas não grava (RFC-0006 §16)."""
import json
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR
import code_guard
from test_hook import run_hook


class CodeGuardTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name) / "granaai"
        (self.repo / ".claude" / "utils").mkdir(parents=True)
        (self.repo / ".claude" / "utils" / "podium").symlink_to(PODIUM_DIR)  # o link da instalação
        self.state = self.repo / ".claude" / "podium"
        self.state.mkdir()

    def judge(self, tool, ti, cwd=None):
        return code_guard.judge(tool, ti, str(cwd or self.repo), self.state)

    def test_edit_of_podium_code_is_denied_by_any_path(self):
        for p in (str(PODIUM_DIR / "esteira.py"), ".claude/utils/podium/esteira.py",
                  str(self.repo / ".claude/utils/podium/static/app.js")):
            self.assertIsNotNone(self.judge("Edit", {"file_path": p}), p)
        self.assertIsNotNone(self.judge("Write", {"file_path": str(self.state / "token")}))

    def test_normal_work_passes(self):
        self.assertIsNone(self.judge("Edit", {"file_path": "apps/api/src/main.ts"}))
        self.assertIsNone(self.judge("Read", {"file_path": str(PODIUM_DIR / "esteira.py")}), "ler pode")
        for cmd in ("nice -n 10 npx jest --maxWorkers=2 x.spec.ts", "git commit -m 'fix: x'",
                    "cat ~/onion-pessoal/.claude/utils/podium/README.md", "grep -rn merge .claude/utils/podium/",
                    "echo ok > /tmp/x.txt"):
            self.assertIsNone(self.judge("Bash", {"command": cmd}), cmd)

    def test_bash_writes_into_podium_are_denied(self):
        for cmd in ("sed -i 's/a/b/' ~/onion-pessoal/.claude/utils/podium/esteira.py",
                    "echo x >> .claude/utils/podium/esteira.py", "rm -f .claude/podium/spool.jsonl",
                    "git -C ~/onion-pessoal commit -am 'fix'", "cp patch.py ~/onion-pessoal/.claude/utils/podium/"):
            self.assertIsNotNone(self.judge("Bash", {"command": cmd}), cmd)

    def test_the_podium_own_repo_is_free(self):
        self.assertIsNone(self.judge("Edit", {"file_path": str(PODIUM_DIR / "esteira.py")}, cwd=PODIUM_DIR))

    def test_hook_denies_and_still_records(self):
        payload = {"session_id": "s1", "hook_event_name": "PreToolUse", "cwd": str(self.repo), "tool_name": "Edit",
                   "tool_input": {"file_path": str(PODIUM_DIR / "esteira.py")}}
        r = run_hook(self.state, "PreToolUse", payload, {"PODIUM_SLOT": "trufflehog"})
        self.assertEqual(r.returncode, 0)
        out = json.loads(r.stdout)["hookSpecificOutput"]
        self.assertEqual(out["permissionDecision"], "deny")
        payload["tool_input"] = {"file_path": str(self.repo / "a.ts")}
        self.assertEqual(run_hook(self.state, "PreToolUse", payload).stdout, "")


if __name__ == "__main__":
    unittest.main()
