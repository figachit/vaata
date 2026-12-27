import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PAGE = (ROOT / "SECURITY.md").read_text(encoding="utf-8")
LINKS_FOR_PEOPLE = {"www.themoviedb.org", "www.opensubtitles.com", "www.nayuki.io"}


class SecurityPageTest(unittest.TestCase):
    def test_every_permission_is_explained(self):
        manifest = (ROOT / "io.github.figachit.Vaata.yml").read_text(encoding="utf-8")
        given = set(re.findall(r"^  - (--\S+)$", manifest.split("cleanup:")[0], re.M))
        self.assertTrue(given)
        self.assertEqual(set(re.findall(r"`(--[^`]+)`", PAGE)), given)

    def test_every_address_is_listed(self):
        files = [p for d in ("src", "qml") for p in (ROOT / d).rglob("*") if p.suffix in (".cpp", ".h", ".qml")]
        files.append(ROOT / "scripts/build.sh")
        code = "".join(p.read_text(encoding="utf-8") for p in files)
        hosts = set(re.findall(r"https?://([\w-]+(?:\.[\w-]+)+)", code)) - LINKS_FOR_PEOPLE
        self.assertEqual([h for h in sorted(hosts) if f"`{h}`" not in PAGE], [])


if __name__ == "__main__":
    unittest.main()
