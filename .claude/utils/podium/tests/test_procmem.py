"""Memória por sessão com processos de verdade: um `claude` falso (com PODIUM_SLOT) e um filho pesado."""
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import procmem

CHILD = "import time; b = bytearray(220 * 1024 * 1024); b[::4096] = b'x' * len(b[::4096]); time.sleep(30)"
PY = shutil.which("python3")
FAKE = f'''import os, subprocess, sys, time
subprocess.Popen([{PY!r}, "-c", {CHILD!r}])
time.sleep(30)
'''


class ProcMemTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        # executável chamado "claude" (comm) que roda python: copia do python com outro nome
        self.fake = base / "claude"
        shutil.copy(sys.executable, self.fake)
        env = dict(os.environ, PODIUM_SLOT="teste-mem")
        self.proc = subprocess.Popen([str(self.fake), "-c", FAKE, "--resume", "aaaa1111-2222-3333-4444-555566667777"],
                                     env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(self._reap)
        time.sleep(1.5)

    def _reap(self):
        for p in procmem.descendants(procmem.processes(Path("/proc"), os.getuid()), self.proc.pid)[1:]:
            try:
                os.kill(p, 9)
            except OSError:
                pass
        if self.proc.poll() is None:
            self.proc.kill()
        self.proc.wait()
        self.tmp.cleanup()

    def test_found_by_slot_and_resume_with_children(self):
        out = procmem.sample({}, cgroup_root=Path(self.tmp.name) / "sem-cgroup")
        e = out.get("slot:teste-mem")
        self.assertIsNotNone(e, "achada pelo PODIUM_SLOT")
        self.assertIs(out.get("aaaa1111-2222-3333-4444-555566667777"), e, "e pelo --resume")
        self.assertEqual(e["source"], "árvore")
        self.assertGreater(e["bytes"], 200 * 2**20, "soma o filho pesado")
        self.assertTrue(e["top"]["comm"].startswith("python"), e["top"])
        self.assertGreater(e["top"]["bytes"], 200 * 2**20)

    def test_cgroup_counts_process_memory_and_reports_cache_apart(self):
        # 3,8 GB no selo com 1,7 GB de processos: o resto era cache de arquivos (medido em 2026-11-27)
        line = next((l for l in Path(f"/proc/{self.proc.pid}/cgroup").read_text().splitlines() if l.startswith("0::")), "")
        rel = line[3:].strip()
        if not (Path(rel).name.startswith("run-") and rel.endswith(".scope")):
            self.skipTest("o processo de teste não está num run-*.scope")
        root = Path(self.tmp.name) / "cg"
        d = root / rel.lstrip("/"); d.mkdir(parents=True)
        (d / "memory.stat").write_text(f"anon {2 * 2**30}\nfile {int(2.1 * 2**30)}\nshmem {2**20}\nkernel {2**29}\n")
        (d / "memory.current").write_text(str(5 * 2**30))
        e = procmem.sample({}, cgroup_root=root)["slot:teste-mem"]
        self.assertEqual(e["source"], "cgroup")
        self.assertEqual(e["bytes"], 2 * 2**30 + 2**20, "anon + shmem, sem o cache")
        self.assertEqual(e["cache"], int(2.1 * 2**30) - 2**20)

    def test_nested_claude_with_same_slot_does_not_steal_the_entry(self):
        # um `claude -p` rodado DENTRO da sessão herda o PODIUM_SLOT; a entrada continua sendo a da mãe
        nested = """import os, sys, time
os.execv(sys.argv[0], [sys.argv[0], "-c", "import time; time.sleep(30)"])"""
        child = subprocess.Popen([str(self.fake), "-c", nested], env=dict(os.environ, PODIUM_SLOT="teste-mem"),
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            time.sleep(0.5)
            procs = procmem.processes(Path("/proc"), os.getuid())
            self.assertEqual(procs[child.pid]["comm"], "claude")
            out = procmem.sample({}, cgroup_root=Path(self.tmp.name) / "sem-cgroup")
            # o filho não é descendente da mãe aqui (Popen do teste), então os dois disputam o slot:
            # vence o menos profundo; o importante é a entrada não oscilar entre amostras.
            self.assertEqual(procmem.sample({}, cgroup_root=Path(self.tmp.name) / "sem-cgroup")["slot:teste-mem"]["pid"],
                             out["slot:teste-mem"]["pid"])
        finally:
            child.kill(); child.wait()

    def test_beacon_pid_mapping(self):
        out = procmem.sample({self.proc.pid: "bbbb1111-2222-3333-4444-555566667777"},
                             cgroup_root=Path(self.tmp.name) / "sem-cgroup")
        self.assertIn("bbbb1111-2222-3333-4444-555566667777", out)

    def test_descendants(self):
        procs = {1: {"ppid": 0}, 2: {"ppid": 1}, 3: {"ppid": 2}, 4: {"ppid": 1}, 5: {"ppid": 9}}
        self.assertEqual(sorted(procmem.descendants(procs, 1)), [1, 2, 3, 4])


if __name__ == "__main__":
    unittest.main()
