import os
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import health

GB = 2**30


class HealthTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.proc, self.cg = base / "proc", base / "cg"
        (self.proc / "pressure").mkdir(parents=True)
        (self.proc / "sys" / "fs" / "inotify").mkdir(parents=True)
        self.cg.mkdir()

    def tearDown(self):
        self.tmp.cleanup()

    def fake(self, avail_gb, slice_gb, load, psi, inotify_limit=128):
        (self.proc / "meminfo").write_text(f"MemTotal: {18 * GB // 1024} kB\nMemAvailable: {int(avail_gb * GB) // 1024} kB\n")
        (self.proc / "loadavg").write_text(f"{load} 1.0 1.0 2/300 1\n")
        (self.proc / "pressure" / "memory").write_text(f"some avg10={psi} avg60=0 avg300=0 total=0\nfull avg10=0 avg60=0 avg300=0 total=0\n")
        (self.proc / "sys" / "fs" / "inotify" / "max_user_instances").write_text(f"{inotify_limit}\n")
        (self.cg / "memory.current").write_text(f"{int(slice_gb * GB)}\n")
        (self.cg / "memory.high").write_text(f"{12 * GB}\n")

    def test_calm_machine(self):
        self.fake(avail_gb=16, slice_gb=1.2, load=2.6, psi=0)
        h = health.sample(self.proc, self.cg, uid=1000, inotify=20, cpus=12)
        self.assertEqual(h["level"], 0)
        self.assertEqual((h["mem_used_gb"], h["slice_gb"], h["slice_high_gb"]), (2.0, 1.2, 12.0))

    def test_tight_machine_like_the_freeze(self):
        # ~10 sessões pesadas: WSL quase nos 18 GB, sessões perto do teto, inotify esgotado.
        self.fake(avail_gb=0.8, slice_gb=11.8, load=40, psi=35)
        h = health.sample(self.proc, self.cg, uid=1000, inotify=128, cpus=12)
        self.assertEqual(h["level"], 2)
        self.assertEqual(h["levels"], {"mem": 2, "slice": 2, "load": 2, "psi": 2, "inotify": 2})

    def test_warning_band(self):
        self.fake(avail_gb=2.5, slice_gb=10.5, load=20, psi=12)
        h = health.sample(self.proc, self.cg, uid=1000, inotify=100, cpus=12)
        self.assertEqual(h["levels"], {"mem": 1, "slice": 1, "load": 1, "psi": 1, "inotify": 1})

    def test_missing_sources_are_unknown_not_zero(self):
        h = health.sample(self.proc, self.cg / "nao-existe", uid=1000, inotify=None, cpus=4)
        self.assertIsNone(h["mem_pct"])
        self.assertIsNone(h["slice_pct"])
        self.assertEqual(h["level"], 0)

    def test_inotify_counter_on_real_proc(self):
        n = health.inotify_instances(Path("/proc"), os.getuid())
        self.assertIsInstance(n, int)


if __name__ == "__main__":
    unittest.main()
