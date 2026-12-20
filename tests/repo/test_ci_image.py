"""Every workflow job that builds runs in the same CI image, pinned by digest (scripts/ci-local.sh --push sets it)."""
import re
import unittest
from pathlib import Path

WORKFLOWS = Path(__file__).resolve().parents[2] / ".github" / "workflows"


class CiImageTest(unittest.TestCase):
    def images(self):
        found = {}
        for f in WORKFLOWS.glob("*.yml"):
            for m in re.finditer(r"^\s+container: (\S+)", f.read_text(encoding="utf-8"), re.M):
                found.setdefault(f.name, []).append(m.group(1))
        return found

    def test_the_builds_use_the_ci_image(self):
        self.assertTrue({"checks.yml", "full-tests.yml", "coverage.yml"} <= set(self.images()))

    def test_one_image_pinned_by_digest(self):
        refs = {r for refs in self.images().values() for r in refs}
        self.assertEqual(len(refs), 1, f"workflows disagree on the image: {sorted(refs)}")
        self.assertRegex(refs.pop(), r"^ghcr\.io/[a-z0-9-]+/urban-octo-fiesta-ci@sha256:[0-9a-f]{64}$")


if __name__ == "__main__":
    unittest.main()
