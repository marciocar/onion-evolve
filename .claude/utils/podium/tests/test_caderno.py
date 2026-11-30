"""Caderno da Mestra: lição proposta com evidência, só o maestro decide, e as aprovadas entram no papel."""
import json
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import caderno as cd


class CadernoTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.c = cd.Caderno(Path(self.tmp.name))

    def test_propose_needs_text_and_evidence_and_no_duplicates(self):
        with self.assertRaises(cd.CadernoError):
            self.c.propose("PRs sobem um por vez", "")
        it = self.c.propose("PRs sobem um por vez", "maestro corrigiu em 27/11 (CHANGELOG)")
        self.assertEqual((it["id"], it["status"]), ("L1", "proposed"))
        with self.assertRaises(cd.CadernoError):
            self.c.propose("prs sobem um por vez", "de novo")

    def test_only_approved_enter_the_role(self):
        a = self.c.propose("A develop não tem pipeline", "maestro, 28/11")
        b = self.c.propose("Regra ruim", "um caso isolado")
        self.assertEqual(self.c.role_section(), "", "proposta não vale")
        self.c.decide(a["id"], "approve")
        self.c.decide(b["id"], "discard")
        sec = self.c.role_section()
        self.assertIn("A develop não tem pipeline", sec)
        self.assertNotIn("Regra ruim", sec)
        self.c.decide(a["id"], "retire")
        self.assertEqual(self.c.role_section(), "", "aposentada sai do papel")

    def test_edit_keeps_original_and_approves(self):
        a = self.c.propose("texto da Mestra", "evidência")
        it = self.c.decide(a["id"], "edit", "texto do maestro")
        self.assertEqual((it["status"], it["text"], it["original"]), ("approved", "texto do maestro", "texto da Mestra"))
        again = cd.Caderno(Path(self.tmp.name))
        self.assertEqual(again.view()[0]["text"], "texto do maestro", "persiste")
        self.assertEqual((Path(self.tmp.name) / cd.NAME).stat().st_mode & 0o777, 0o600)

    def test_general_lesson_becomes_a_diary_entry_in_the_onion_format(self):
        repo = Path(self.tmp.name) / "repo"
        (repo / ".claude").mkdir(parents=True)
        (repo / ".claude" / ".onion-version").write_text("framework: onion-evolve\ninstance: granaai\n")
        a = self.c.propose("Conferir pendências antes e depois do lote", "maestro, 28/11 07:22", "geral")
        it = self.c.decide(a["id"], "edit", "Confira pendências e fases antes e depois de cada lote")
        p = cd.diary_entry(repo, it, now=time.mktime(time.strptime("2026-11-29", "%Y-%m-%d")))
        text = p.read_text()
        self.assertEqual(p.parent, repo / ".claude" / "diary")
        self.assertTrue(p.name.startswith("2026-11-29-podium-confira-pendencias"))
        for field in ("instance: granaai", "type: learning", "classification: protected", "review_after: 2027-02-27",
                      "conflict_class: static", "## Signal", "## Evidence", "## Next crumb", "a proposta original era"):
            self.assertIn(field, text, field)

    def test_invalid_transitions(self):
        a = self.c.propose("x", "y")
        with self.assertRaises(cd.CadernoError):
            self.c.decide(a["id"], "retire")
        self.c.decide(a["id"], "approve")
        with self.assertRaises(cd.CadernoError):
            self.c.decide(a["id"], "discard")


if __name__ == "__main__":
    unittest.main()
