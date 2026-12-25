"""scripts/soak.py tells memory that settles from memory that keeps growing."""
import importlib.util
import sys
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
sys.path.insert(0, str(SCRIPTS))
SPEC = importlib.util.spec_from_file_location("soak", SCRIPTS / "soak.py")
soak = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(soak)


class SoakTest(unittest.TestCase):
    def test_caches_that_fill_first_are_fine(self):
        self.assertFalse(soak.verdict([200, 260, 300, 310, 312, 309, 311, 313, 310])[1])

    def test_steady_growth_is_not(self):
        self.assertEqual(soak.verdict([200 + 10 * i for i in range(9)]), (30, True))


if __name__ == "__main__":
    unittest.main()
