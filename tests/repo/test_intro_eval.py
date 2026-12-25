"""scripts/intro-eval.py tells a skip that takes a scene from one that misses a little of the intro."""
import importlib.util
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
SPEC = importlib.util.spec_from_file_location("intro_eval", SCRIPTS / "intro-eval.py")
ev = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ev)


class IntroEvalTest(unittest.TestCase):
    def test_intro(self):
        truth = (20.0, 65.0)
        self.assertEqual(ev.classify("intro", truth, (20.5, 66.0)), "ok")
        self.assertEqual(ev.classify("intro", truth, (20.0, 78.0)), "wrong")  # jumps over a scene
        self.assertEqual(ev.classify("intro", truth, (10.0, 65.0)), "wrong")  # takes the cold open's end
        self.assertEqual(ev.classify("intro", truth, (20.0, 50.0)), "short")
        self.assertEqual(ev.classify("intro", truth, (30.0, 65.0)), "late")
        self.assertEqual(ev.classify("intro", truth, None), "missed")
        self.assertEqual(ev.classify("intro", None, (1.0, 40.0)), "wrong")
        self.assertEqual(ev.classify("intro", None, None), "ok")

    def test_credits(self):
        self.assertEqual(ev.classify("credits", (420.0, 480.0), (419.0, 480.0)), "ok")
        self.assertEqual(ev.classify("credits", (420.0, 480.0), (80.0, 400.0)), "wrong")  # Up next cuts the episode
        self.assertEqual(ev.classify("credits", (420.0, 480.0), (430.0, 480.0)), "late")

    def test_parse(self):
        self.assertEqual(ev.parse("/a/b: c.mkv: intro 5.0-51.0, credits none"), ((5.0, 51.0), None))
        with self.assertRaises(ValueError):
            ev.parse("warning: something")


if __name__ == "__main__":
    unittest.main()
