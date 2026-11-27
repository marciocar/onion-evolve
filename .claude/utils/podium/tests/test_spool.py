import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import spool

WRITER = """
import sys
sys.path.insert(0, sys.argv[1])
import spool
for i in range(int(sys.argv[4])):
    spool.append(sys.argv[2], {"w": int(sys.argv[3]), "i": i, "pad": "x" * 9000})
"""


class SpoolTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_missing_file_reads_empty(self):
        self.assertEqual(spool.read_from(self.dir, 0), ([], 0, 0))

    def test_append_and_incremental_read(self):
        spool.append(self.dir, {"a": 1})
        spool.append(self.dir, {"a": 2, "txt": "ação ü"})
        recs, off, bad = spool.read_from(self.dir, 0)
        self.assertEqual([r["a"] for r in recs], [1, 2])
        self.assertEqual(recs[1]["txt"], "ação ü")
        self.assertEqual(bad, 0)
        spool.append(self.dir, {"a": 3})
        recs, off2, _ = spool.read_from(self.dir, off)
        self.assertEqual([r["a"] for r in recs], [3])
        self.assertGreater(off2, off)

    def test_partial_last_line_is_left_for_later(self):
        spool.append(self.dir, {"a": 1})
        with open(spool.spool_path(self.dir), "ab") as f:
            f.write(b'{"a": 2')
        recs, off, _ = spool.read_from(self.dir, 0)
        self.assertEqual([r["a"] for r in recs], [1])
        with open(spool.spool_path(self.dir), "ab") as f:
            f.write(b"}\n")
        recs, _, _ = spool.read_from(self.dir, off)
        self.assertEqual([r["a"] for r in recs], [2])

    def test_invalid_lines_are_counted_and_skipped(self):
        with open(spool.spool_path(self.dir), "wb") as f:
            f.write(b'{"a": 1}\nnot json\n[1,2]\n{"a": 2}\n')
        recs, _, bad = spool.read_from(self.dir, 0)
        self.assertEqual([r["a"] for r in recs], [1, 2])
        self.assertEqual(bad, 2)

    def test_truncated_file_restarts_from_zero(self):
        spool.append(self.dir, {"a": 1})
        spool.append(self.dir, {"a": 2})
        _, off, _ = spool.read_from(self.dir, 0)
        spool.spool_path(self.dir).write_text('{"a": 9}\n')
        recs, _, _ = spool.read_from(self.dir, off)
        self.assertEqual([r["a"] for r in recs], [9])

    def test_concurrent_writers_never_interleave(self):
        writers, per = 20, 25
        procs = [
            subprocess.Popen([sys.executable, "-I", "-c", WRITER, str(PODIUM_DIR), str(self.dir), str(w), str(per)])
            for w in range(writers)
        ]
        for p in procs:
            self.assertEqual(p.wait(timeout=60), 0)
        recs, _, bad = spool.read_from(self.dir, 0)
        self.assertEqual(bad, 0)
        self.assertEqual(len(recs), writers * per)
        seen = {(r["w"], r["i"]) for r in recs}
        self.assertEqual(len(seen), writers * per)

    def test_file_mode_is_private(self):
        spool.append(self.dir, {"a": 1})
        mode = spool.spool_path(self.dir).stat().st_mode & 0o777
        self.assertEqual(mode, 0o600)


if __name__ == "__main__":
    unittest.main()
