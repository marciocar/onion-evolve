"""O dia da Mestra: fechamento às 20h uma vez por dia, nota de passagem e o bom dia da Mestra nova."""
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import dia as dm


def at(day, hour):
    return time.mktime(time.strptime(f"{day} {hour:02d}:00", "%Y-%m-%d %H:%M"))


class DiaTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = dm.Dia(Path(self.tmp.name))

    def test_closing_once_a_day_from_20h(self):
        self.assertFalse(self.d.closing_due(at("2026-11-29", 19)))
        self.assertTrue(self.d.closing_due(at("2026-11-29", 20)))
        self.d.closing_asked(at("2026-11-29", 20))
        self.assertFalse(self.d.closing_due(at("2026-11-29", 22)), "uma vez por dia")
        self.assertTrue(self.d.closing_due(at("2026-11-30", 20)))

    def test_rotation_and_morning_prompt_carry_the_handoff(self):
        self.assertTrue(self.d.rotation_due(at("2026-11-29", 9)), "Mestra sem registro conta como antiga")
        self.d.mestra_started(at("2026-11-29", 9))
        self.assertFalse(self.d.rotation_due(at("2026-11-29", 15)))
        self.assertTrue(self.d.rotation_due(at("2026-11-30", 8)))
        self.assertIn("Não houve nota de passagem", self.d.morning_prompt(at("2026-11-30", 8)))
        self.d.set_passagem("- #2162 em produção\n- falta a resposta do Marcio", at("2026-11-29", 20))
        p = self.d.morning_prompt(at("2026-11-30", 8))
        self.assertIn("(2026-11-29)", p)
        self.assertIn("falta a resposta do Marcio", p)
        self.assertIn("Bom dia", p)
        self.assertTrue(self.d.wrote_since_start())
        self.d.mestra_started(at("2026-11-30", 8))
        self.assertFalse(self.d.wrote_since_start(), "a nota de ontem não vale para a Mestra aberta depois dela")
        with self.assertRaises(ValueError):
            self.d.set_passagem("  ")
        self.assertEqual(dm.Dia(Path(self.tmp.name)).view()["passagem"]["day"], "2026-11-29", "persiste")


if __name__ == "__main__":
    unittest.main()
