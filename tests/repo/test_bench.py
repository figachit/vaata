"""scripts/bench.py calls a moment worse only when it is worse than the baseline by more than the noise."""
import importlib.util
import sys
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
sys.path.insert(0, str(SCRIPTS))
SPEC = importlib.util.spec_from_file_location("bench", SCRIPTS / "bench.py")
bench = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bench)

OK = {"missed": 2, "p99": 18.0, "worst": 40.0, "memory": 300.0}


class BenchTest(unittest.TestCase):
    def test_noise_is_not_a_regression(self):
        self.assertEqual(bench.regressions({"grid": {**OK, "missed": 6, "memory": 320.0}}, {"grid": OK}), [])

    def test_a_worse_moment_is_named(self):
        self.assertEqual(bench.regressions({"grid": {**OK, "missed": 20}}, {"grid": OK}), ["grid: missed went from 2 to 20"])

    def test_a_new_moment_has_nothing_to_compare_with(self):
        self.assertEqual(bench.regressions({"new": OK}, {"grid": OK}), [])


if __name__ == "__main__":
    unittest.main()
