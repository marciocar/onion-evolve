"""Guarda do código do Pódio nas sessões atendidas: lê, mas não grava (RFC-0006 §16)."""
import json
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR
import code_guard
from test_hook import run_hook

_REPO = code_guard._code_repo(PODIUM_DIR)
try:
    REPO_HOME = "~/" + str(_REPO.relative_to(Path.home()))
except ValueError:
    REPO_HOME = str(_REPO)


class CodeGuardTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name) / "meurepo"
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
                    f"git -C {REPO_HOME} commit -am 'fix'", f"cp patch.py {REPO_HOME}/.claude/utils/podium/",
                    f"sed -e s/a/b/ -i {PODIUM_DIR}/server.py", "sed --in-place s/a/b/ .claude/podium/token"):
            self.assertIsNotNone(self.judge("Bash", {"command": cmd}), cmd)

    def test_a_cd_into_the_podium_repo_does_not_open_the_door(self):
        self.assertIsNotNone(self.judge("Edit", {"file_path": str(PODIUM_DIR / "esteira.py")}, cwd=PODIUM_DIR))

    def test_vendored_layout_guards_the_code_but_not_the_project(self):
        """O Pódio dentro do próprio repositório atendido (como o Onion vendoriza)."""
        repo = Path(self.tmp.name) / "adotante"
        code = repo / ".claude" / "utils" / "podium"
        code.mkdir(parents=True); (repo / ".git").mkdir()
        state = repo / ".claude" / "podium"; state.mkdir()
        j = lambda tool, ti: code_guard.judge(tool, ti, str(repo), state, code_dir=code)
        self.assertIsNotNone(j("Write", {"file_path": str(code / "server.py")}))
        self.assertIsNotNone(j("Write", {"file_path": ".claude/podium/token"}))
        self.assertIsNotNone(j("Bash", {"command": f"rm {code}/server.py"}))
        for cmd in (f"rm -rf {repo}/dist", f"npm test > {repo}-feat-x/out.txt", f"rm -rf ../adotante-feat-x/dist",
                    "git commit -m 'chore: sobe o adotante para 5.2'"):
            self.assertIsNone(j("Bash", {"command": cmd}), cmd)
        self.assertIsNone(j("Edit", {"file_path": str(repo / "src" / "a.ts")}))

    def test_mentions_that_are_not_writes_pass(self):
        name = code_guard._code_repo(PODIUM_DIR).name
        for cmd in (f"echo {name} é bom > notas.txt", "cat .claude/podium/server.json | head",
                    f"grep -rn x {REPO_HOME}/README.md"):
            self.assertIsNone(self.judge("Bash", {"command": cmd}), cmd)

    def test_hook_denies_and_still_records(self):
        payload = {"session_id": "s1", "hook_event_name": "PreToolUse", "cwd": str(self.repo), "tool_name": "Edit",
                   "tool_input": {"file_path": str(PODIUM_DIR / "esteira.py")}}
        r = run_hook(self.state, "PreToolUse", payload, {"PODIUM_SLOT": "secret-scan"})
        self.assertEqual(r.returncode, 0)
        out = json.loads(r.stdout)["hookSpecificOutput"]
        self.assertEqual(out["permissionDecision"], "deny")
        payload["tool_input"] = {"file_path": str(self.repo / "a.ts")}
        self.assertEqual(run_hook(self.state, "PreToolUse", payload).stdout, "")


if __name__ == "__main__":
    unittest.main()
