"""Opacity fades use Fade (qml/Fade.qml), so they all keep their time with Reduce motion and read the same way."""
import unittest
from pathlib import Path

QML = Path(__file__).resolve().parents[2] / "qml"


class FadesTest(unittest.TestCase):
    def test_no_hand_made_fade(self):
        found = [f"{p.name}:{n}: {line.strip()}" for p in sorted(QML.glob("*.qml"))
                 for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1) if "Behavior on opacity" in line]
        self.assertEqual(found, [], "use `Fade on opacity { duration: ... }`")


if __name__ == "__main__":
    unittest.main()
