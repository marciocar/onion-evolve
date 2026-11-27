import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR
import installer
import paths

ONION_LIKE = {
    "permissions": {"allow": ["Bash(git status)"], "additionalDirectories": ["/x"]},
    "enabledMcpjsonServers": ["a"],
    "hooks": {
        "Stop": [{"hooks": [{"type": "command", "command": "bash other-stop.sh"}]}],
        "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "bash guard.sh"}]}],
    },
}


class MergeTest(unittest.TestCase):
    sdir = Path("/repo/.claude/podium")

    def test_merge_adds_all_events_and_keeps_others(self):
        out = installer.merge(ONION_LIKE, self.sdir)
        self.assertEqual(out["permissions"], ONION_LIKE["permissions"])
        self.assertEqual(out["enabledMcpjsonServers"], ["a"])
        for event, matcher, timeout in installer.EVENTS:
            ours = [g for g in out["hooks"][event] if any(installer._is_ours(h) for h in g["hooks"])]
            self.assertEqual(len(ours), 1, event)
            self.assertEqual(ours[0].get("matcher"), matcher)
            self.assertEqual(ours[0]["hooks"][0]["timeout"], timeout)
        self.assertIn({"hooks": [{"type": "command", "command": "bash other-stop.sh"}]}, out["hooks"]["Stop"])

    def test_merge_is_idempotent(self):
        once = installer.merge(ONION_LIKE, self.sdir)
        self.assertEqual(installer.merge(once, self.sdir), once)

    def test_strip_restores_original(self):
        self.assertEqual(installer.strip(installer.merge(ONION_LIKE, self.sdir)), ONION_LIKE)
        self.assertEqual(installer.strip(installer.merge({}, self.sdir)), {})

    def test_strip_does_not_touch_mixed_groups_of_others(self):
        mixed = {"hooks": {"Stop": [{"hooks": [
            {"type": "command", "command": "bash keep.sh"},
            {"type": "command", "command": installer.build_command(self.sdir, "Stop")},
        ]}]}}
        self.assertEqual(installer.strip(mixed),
                         {"hooks": {"Stop": [{"hooks": [{"type": "command", "command": "bash keep.sh"}]}]}})

    def test_command_quotes_state_dir(self):
        cmd = installer.build_command(Path("/a b/'c"), "Stop")
        self.assertIn("\"$CLAUDE_PROJECT_DIR/.claude/utils/podium/podium_hook.py\"", cmd)
        self.assertTrue(cmd.endswith(" Stop"))
        self.assertNotIn("--state-dir /a b", cmd)


class InstallOnDiskTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name) / "repo"
        (self.repo / ".claude").mkdir(parents=True)
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True)
        self.settings = self.repo / ".claude" / "settings.local.json"

    def tearDown(self):
        self.tmp.cleanup()

    def test_install_uninstall_roundtrip(self):
        self.settings.write_text(json.dumps(ONION_LIKE))
        installer.install(self.repo)
        self.assertTrue(installer.installed(self.repo))
        link = self.repo / paths.LINK_SUBDIR
        self.assertTrue(link.is_symlink())
        self.assertEqual(link.resolve(), PODIUM_DIR)
        self.assertTrue((self.repo / paths.STATE_SUBDIR).is_dir())
        self.assertEqual(len(list(self.settings.parent.glob("settings.local.json.podium-bak-*"))), 1)
        msgs = installer.install(self.repo)
        self.assertIn("hooks já instalados; nada mudou", msgs)
        installer.uninstall(self.repo)
        self.assertEqual(json.loads(self.settings.read_text()), ONION_LIKE)
        self.assertFalse(link.exists())

    def test_install_excludes_state_from_git(self):
        self.assertFalse(installer.state_ignored(self.repo))
        installer.install(self.repo)
        self.assertTrue(installer.state_ignored(self.repo))
        exclude = (self.repo / ".git" / "info" / "exclude").read_text()
        self.assertEqual(exclude.count(installer.EXCLUDE_LINE), 1)
        installer.install(self.repo)
        self.assertEqual((self.repo / ".git" / "info" / "exclude").read_text(), exclude, "idempotente")
        st = self.repo / ".claude" / "podium" / "spool.jsonl"
        st.write_text("{}\n")
        subprocess.run(["git", "-C", str(self.repo), "add", "-f", str(st)], check=True)
        self.assertEqual(installer.state_tracked(self.repo), [".claude/podium/spool.jsonl"])
        self.assertTrue(any("ATENÇÃO" in m for m in installer.install(self.repo)))

    def test_install_without_settings_file(self):
        installer.install(self.repo)
        data = json.loads(self.settings.read_text())
        self.assertEqual(set(data), {"hooks"})

    def test_invalid_json_aborts_without_writing(self):
        self.settings.write_text("{ broken")
        with self.assertRaises(installer.InstallError):
            installer.install(self.repo)
        self.assertEqual(self.settings.read_text(), "{ broken")

    def test_foreign_link_aborts(self):
        link = self.repo / paths.LINK_SUBDIR
        link.parent.mkdir(parents=True)
        link.symlink_to(self.repo)
        with self.assertRaises(installer.InstallError):
            installer.install(self.repo)
        self.assertFalse(self.settings.exists())


if __name__ == "__main__":
    unittest.main()
