"""Runner contra um tmux de verdade, num servidor isolado (tmux -L) e com um falso `claude`."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import uuid
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import runner as rn

FAKE_CLAUDE = r'''#!/usr/bin/env python3
import json, os, sys, tty, termios
out = os.environ["FAKE_OUT"]
with open(out + ".argv", "w") as f:
    json.dump({"argv": sys.argv[1:], "slot": os.environ.get("PODIUM_SLOT"), "cwd": os.getcwd()}, f)
fd = sys.stdin.fileno()
tty.setraw(fd)
sys.stdout.write("❯ pronto\r\n"); sys.stdout.flush()
with open(out, "ab", buffering=0) as log:
    while True:
        b = os.read(fd, 1024)
        if not b:
            break
        log.write(b)
'''


@unittest.skipUnless(shutil.which("tmux"), "tmux ausente")
class RunnerRealTmuxTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.repo = base / "meu.repo"
        self.repo.mkdir()
        g = ["git", "-C", str(self.repo)]
        subprocess.run([*g, "init", "-q", "-b", "master"], check=True)
        subprocess.run([*g, "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-q", "--allow-empty", "-m", "i"], check=True)
        self.fake = base / "claude"
        self.fake.write_text(FAKE_CLAUDE)
        self.fake.chmod(0o755)
        self.out = base / "keys.bin"
        self.socket = "podium-test-" + uuid.uuid4().hex[:8]
        os.environ["FAKE_OUT"] = str(self.out)
        self.r = rn.Runner(self.repo, claude_bin=str(self.fake), socket=self.socket)

    def tearDown(self):
        subprocess.run(["tmux", "-L", self.socket, "kill-server"], capture_output=True)
        os.environ.pop("FAKE_OUT", None)
        # O falso claude pode estar subindo e gravando na pasta: espera ele morrer antes de apagá-la
        # (corrida achada em 1 de 8 rodadas: "Directory not empty").
        end = time.time() + 5
        while time.time() < end and subprocess.run(["pgrep", "-f", str(self.fake)], capture_output=True).returncode == 0:
            time.sleep(0.05)
        self.tmp.cleanup()

    def keys(self, wait_for=b"", timeout=5):
        end = time.time() + timeout
        while time.time() < end:
            data = self.out.read_bytes() if self.out.exists() else b""
            if wait_for in data:
                return data
            time.sleep(0.1)
        return self.out.read_bytes() if self.out.exists() else b""

    def argv(self):
        p = Path(str(self.out) + ".argv")
        for _ in range(50):
            if p.exists():
                return json.loads(p.read_text())
            time.sleep(0.1)
        self.fail("o falso claude não subiu")

    def test_name_prefix_is_sanitized(self):
        self.assertEqual(self.r.tmux_name("x-1"), "podium-meu-repo-x-1")

    def test_create_type_interrupt_kill(self):
        info = self.r.create("Auth-JWT")
        self.assertEqual(info["slot"], "auth-jwt")
        a = self.argv()
        self.assertEqual((a["slot"], a["argv"], a["cwd"]), ("auth-jwt", [], str(self.repo.resolve())))
        self.assertTrue(self.r.wait_ready("auth-jwt", timeout=5))
        self.assertEqual(self.r.live_slots(), {"auth-jwt"})
        marker = Path(self.tmp.name) / "pwned"
        self.r.type_text("auth-jwt", f"linha 1 ção\n$(touch {marker}) `id`; rm -rf /\nfim")
        data = self.keys(b"fim\r")
        self.assertIn("linha 1 ção".encode(), data)
        self.assertIn(b"\x1b\r", data, "quebra de linha vai como Alt+Enter")
        self.assertIn(f"$(touch {marker}) `id`; rm -rf /".encode(), data, "texto literal, sem shell")
        self.assertFalse(marker.exists())
        self.r.interrupt("auth-jwt")
        self.r.focus_out("auth-jwt")
        data = self.keys(b"\x1b[O")
        self.assertIn(b"\x1b[O", data)
        self.r.press("auth-jwt", "2")
        self.assertIn(b"2", self.keys(b"\x1b[O2"))
        self.assertIn("❯ pronto", self.r.pane("auth-jwt"))
        self.assertIn(self.socket, self.r.attach_hint("auth-jwt"))
        self.r.kill("auth-jwt")
        self.assertEqual(self.r.live_slots(), set())

    def test_create_with_worktree_and_reopen(self):
        info = self.r.create("tela-nova", worktree=True)
        wt = self.repo.parent / "meu.repo-tela-nova"
        self.assertEqual((info["worktree"], info["branch"]), (str(wt), "feature/tela-nova"))
        self.assertTrue(wt.is_dir())
        self.assertEqual(self.argv()["argv"], ["--add-dir", str(wt)])
        with self.assertRaises(rn.RunnerError):
            self.r.create("tela-nova", worktree=True)
        self.r.kill("tela-nova")
        Path(str(self.out) + ".argv").unlink()
        self.r.reopen("tela-nova", "0cb3cc4b-1111-2222-3333-444455556666")
        self.assertEqual(self.argv()["argv"], ["--resume", "0cb3cc4b-1111-2222-3333-444455556666"])

    def test_errors_are_clear(self):
        for bad in ("", "a", "Com Espaço", "x" * 41, "../etc", "-x"):
            with self.assertRaises(rn.RunnerError, msg=bad):
                self.r.create(bad)
        with self.assertRaises(rn.RunnerError):
            self.r.type_text("nao-existe", "oi")
        with self.assertRaises(rn.RunnerError):
            self.r.type_text(None, "oi")
        self.r.create("ok-1")
        with self.assertRaises(rn.RunnerError):
            self.r.create("ok-1")
        with self.assertRaises(rn.RunnerError):
            self.r.type_text("ok-1", "   ")
        with self.assertRaises(rn.RunnerError):
            self.r.type_text("ok-1", "x" * (rn.MAX_TEXT + 1))
        with self.assertRaises(rn.RunnerError):
            self.r.press("ok-1", "C-c")
        with self.assertRaises(rn.RunnerError):
            self.r.reopen("ok-2", "não é id")

    def test_attach_hint_windows(self):
        hint = self.r.attach_hint("x-1")
        self.assertEqual(self.r.attach_hint_windows("x-1", env={"WSL_DISTRO_NAME": "Ubuntu"}), "wsl -d Ubuntu " + hint)
        self.assertIsNone(self.r.attach_hint_windows("x-1", env={}))
        self.assertIsNone(self.r.attach_hint_windows("x-1", env={"WSL_DISTRO_NAME": "a b; rm"}), "distro estranha não vira comando")

    def test_default_launch_goes_through_user_shell_without_interpolation(self):
        r = rn.Runner(self.repo, socket=self.socket)
        argv = r.claude_argv(["--resume", "abc; rm -rf ~", "--add-dir", "/x y"])
        self.assertEqual(argv[:4], ["bash", "-lic", 'claude "$@"', "claude"])
        self.assertEqual(argv[4:], ["--resume", "abc; rm -rf ~", "--add-dir", "/x y"], "argumentos intactos, como $1..$n")
        self.assertEqual(self.r.claude_argv(["-x"]), [str(self.fake), "-x"])

    def test_live_slots_without_server_is_empty_not_unknown(self):
        self.assertEqual(self.r.live_slots(), set())


class SubmitCheckTest(unittest.TestCase):
    """Medido em 2026-11-28: o Enter virou quebra de linha e a mensagem ficou parada na caixa; o runner confere."""
    def runner_with_pane(self, panes):
        calls = []
        def fake(argv, **kw):
            calls.append(argv)
            if "capture-pane" in argv:
                return subprocess.CompletedProcess(argv, 0, panes.pop(0) if panes else EMPTY, "")
            return subprocess.CompletedProcess(argv, 0, "", "")
        r = rn.Runner(Path("/tmp/repo"), exec_fn=fake)
        r.exists = lambda slot: True
        return r, calls

    def test_box_reading(self):
        r, _ = self.runner_with_pane([STUCK])
        self.assertTrue(r.input_has_text("x"))
        r, _ = self.runner_with_pane([EMPTY])
        self.assertFalse(r.input_has_text("x"))

    def test_presses_enter_again_when_text_stays_in_the_box(self):
        rn.SUBMIT_CHECK_S, old = 0, rn.SUBMIT_CHECK_S
        self.addCleanup(setattr, rn, "SUBMIT_CHECK_S", old)
        r, calls = self.runner_with_pane([STUCK, EMPTY])
        r.type_text("x", "[texto colado 1]")
        enters = [a for a in calls if a[-1] == "Enter"]
        self.assertEqual(len(enters), 2, "um Enter normal e um de confirmação")

    def test_control_characters_never_reach_the_tui(self):
        rn.SUBMIT_CHECK_S, old = 0, rn.SUBMIT_CHECK_S
        self.addCleanup(setattr, rn, "SUBMIT_CHECK_S", old)
        r, calls = self.runner_with_pane([EMPTY])
        r.type_text("x", "[Mestra] oi\x15/exit\x03\x1bZ\tok\nfim")
        typed = [a[-1] for a in calls if "-l" in a]
        self.assertEqual(typed, ["[Mestra] oi/exitZ\tok", "fim"], "Ctrl-U, Ctrl-C e ESC saem; tab e quebra ficam")


RULE = "─" * 60
EMPTY = f"✻ Cogitated for 18s · done 6:28 PM\n{RULE}\n❯ \n{RULE}\n  ⏵⏵ auto mode on"
STUCK = f"✻ Cogitated for 18s\n{RULE}\n❯ [texto colado 1]\n\n  [texto colado 1] = 1 linhas no arquivo\n{RULE}\n  ⏵⏵ auto mode on"


if __name__ == "__main__":
    unittest.main()
