import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import commands


def write(path: Path, text: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


class CommandsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.repo = base / "repo"
        self.home = base / "home"
        c = self.repo / ".claude" / "commands"
        write(c / "engineer" / "work.md", "---\nname: work\ndescription: |\n  Continua o trabalho numa feature ativa:\n  lê a sessão.\nargument-hint: \"[slug]\"\n---\n# x\n")
        write(c / "onion.md", "---\ndescription: 'Ponto de entrada'\n---\n")
        write(c / "engineer" / "README.md", "# só índice\n")
        write(c / "common" / "prompts" / "x.md", "---\ndescription: fragmento\n---\n")
        write(c / "semfront.md", "# sem frontmatter\n")
        write(self.repo / ".claude" / "skills" / "onion-research" / "SKILL.md",
              "---\nname: onion-research\ndescription: >\n  Pesquisa com a lente do Onion.\n---\n")
        write(self.repo / ".claude" / "skills" / "interna" / "SKILL.md",
              "---\nname: interna\nuser-invocable: false\ndescription: x\n---\n")
        write(self.home / ".claude" / "commands" / "onion.md", "---\ndescription: versão pessoal\n---\n")
        write(self.home / ".claude" / "commands" / "pessoal.md", "---\ndescription: meu comando\n---\n")

    def tearDown(self):
        self.tmp.cleanup()

    def items(self):
        return {c["name"]: c for c in commands.discover(self.repo, self.home)}

    def test_names_from_path_and_block_descriptions(self):
        it = self.items()
        self.assertEqual(it["engineer:work"]["description"], "Continua o trabalho numa feature ativa: lê a sessão.")
        self.assertEqual(it["engineer:work"]["hint"], "[slug]")
        self.assertEqual(it["onion-research"]["description"], "Pesquisa com a lente do Onion.")
        self.assertEqual(it["semfront"]["description"], "")

    def test_excludes_readme_common_and_non_invocable(self):
        it = self.items()
        self.assertNotIn("engineer:README", it)
        self.assertNotIn("common:prompts:x", it)
        self.assertNotIn("interna", it)

    def test_precedence_project_over_user_over_builtin(self):
        it = self.items()
        self.assertEqual(it["onion"]["source"], "projeto")
        self.assertEqual(it["onion"]["description"], "Ponto de entrada")
        self.assertEqual(it["pessoal"]["source"], "usuário")
        self.assertEqual(it["clear"]["source"], "nativo")
        self.assertTrue(it["model"]["menu"])
        self.assertFalse(it["compact"]["menu"])

    def test_long_description_is_clipped(self):
        write(self.repo / ".claude" / "commands" / "longo.md", "---\ndescription: " + "a " * 200 + "\n---\n")
        self.assertLessEqual(len(self.items()["longo"]["description"]), commands.MAX_DESC)

    def test_catalog_cache(self):
        cat = commands.Catalog(self.repo, self.home)
        n = len(cat.get(now=100))
        write(self.repo / ".claude" / "commands" / "novo.md", "---\ndescription: novo\n---\n")
        self.assertEqual(len(cat.get(now=110)), n, "dentro do cache")
        self.assertEqual(len(cat.get(now=200)), n + 1, "depois do cache")


if __name__ == "__main__":
    unittest.main()
