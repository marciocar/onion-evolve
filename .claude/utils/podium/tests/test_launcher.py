import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import launcher


class LauncherTest(unittest.TestCase):
    def test_render_fills_values(self):
        text = launcher.render(Path("/home/julin/granaai"), 7801, "Ubuntu")
        self.assertIn('$Repo = "/home/julin/granaai"', text)
        self.assertIn("$Port = 7801", text)
        self.assertIn('$Distro = "Ubuntu"', text)
        self.assertIn(str(PODIUM_DIR), text)
        for marker in ("__REPO__", "__CODE__", "__PORT__", "__DISTRO__", "__REPO_NAME__"):
            self.assertNotIn(marker, text)

    def test_render_rejects_unsafe_values(self):
        for repo, distro in ((Path("/home/x/a'b"), "Ubuntu"), (Path("/home/x/a$b"), "Ubuntu"),
                             (Path("/home/x/ok"), "Ubu`ntu"), (Path('/home/x/"q'), "Ubuntu")):
            with self.assertRaises(launcher.LauncherError):
                launcher.render(repo, 7801, distro)


if __name__ == "__main__":
    unittest.main()
