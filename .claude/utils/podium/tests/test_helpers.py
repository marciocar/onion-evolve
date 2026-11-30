"""Ajudantes da Mestra: uma por pedido do cartão, isoladas, em paralelo com limite, e nunca presas."""
import tempfile
import threading
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import helpers as hp


class FakeProc:
    def __init__(self):
        self.done = threading.Event()
        self.rc = 0
    def wait(self, timeout=None):
        if not self.done.wait(timeout or 5):
            raise hp.subprocess.TimeoutExpired("x", timeout)
        return self.rc
    def kill(self):
        self.rc = -9; self.done.set()


class HelpersTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        d = Path(self.tmp.name)
        (d / "role.md").write_text("# papel da Mestra\n")
        self.procs, self.calls, self.finished = [], [], []

        def popen(argv, **kw):
            self.calls.append((argv, kw))
            p = FakeProc(); self.procs.append(p); return p
        self.h = hp.Helpers(d, d, lambda: d / "role.md", on_done=lambda job, rc, tail: self.finished.append((job["sid"], rc)),
                            popen=popen, claude_bin="claude")

    def test_parallel_limit_and_queue_position(self):
        for i in range(5):
            self.h.enqueue(f"s{i}", f"slot{i}", "analyze", f"Analise slot{i}")
        self.assertEqual(len(self.h.tick(0)), 3, "no máximo 3 ao mesmo tempo")
        self.assertEqual(self.h.position("s3"), 1)
        self.assertEqual(self.h.position("s4"), 2)
        self.assertEqual(self.h.tick(0), [], "sem vaga")
        self.procs[0].done.set()
        for _ in range(50):
            if self.finished:
                break
            threading.Event().wait(0.02)
        self.assertEqual(self.finished[0][0], "s0")
        self.assertEqual([j["sid"] for j in self.h.tick(0)], ["s3"], "a vaga liberada vai para a próxima da fila")
        for p in self.procs:
            p.done.set()

    def test_pressured_machine_runs_one(self):
        for i in range(3):
            self.h.enqueue(f"s{i}", f"slot{i}", "resolve", "x")
        self.assertEqual(len(self.h.tick(1)), 1)
        for p in self.procs:
            p.done.set()

    def test_helper_is_a_mestra_slot_with_role_addendum_and_locked_tools(self):
        self.h.enqueue("s1", "liquidacoes", "finalize", "Deixe pronta")
        self.h.tick(0)
        argv, kw = self.calls[0]
        self.assertTrue(kw["env"]["PODIUM_SLOT"].startswith("mestra-aj-"), "mesma chave e mesmo veto da Mestra")
        self.assertIn("SendMessage", argv[argv.index("--disallowedTools") + 1])
        self.assertEqual(argv[argv.index("--permission-mode") + 1], "auto", "o mesmo modo da Mestra; dontAsk negava leituras")
        role = Path(argv[argv.index("--append-system-prompt-file") + 1]).read_text()
        self.assertIn("UMA sessão: `liquidacoes`", role)
        self.assertIn("nunca proponha lote", role)
        self.procs[0].done.set()

    def test_new_request_on_same_session_replaces_the_queued_one(self):
        for i in range(3):
            self.h.enqueue(f"busy{i}", "x", "analyze", "x")
        self.h.tick(0)
        self.h.enqueue("s9", "nove", "analyze", "a")
        self.h.enqueue("s9", "nove", "resolve", "b")
        self.assertEqual([j["mode"] for j in self.h.view()["queued"]], ["resolve"])
        for p in self.procs:
            p.done.set()


if __name__ == "__main__":
    unittest.main()
