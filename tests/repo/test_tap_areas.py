"""Whether the real pointer is over something is asked in one place, TapArea (qml/TapArea.qml): a tile or row that draws
its own look uses a TapArea and reads its `hovering`, not containsMouse with app.hoverAt by hand."""
import unittest
from pathlib import Path

QML = Path(__file__).resolve().parents[2] / "qml"


class TapAreasTest(unittest.TestCase):
    def test_no_hand_made_hover(self):
        found = [f"{p.name}:{n}: {line.strip()}" for p in sorted(QML.glob("*.qml")) if p.name != "TapArea.qml"
                 for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1)
                 if "containsMouse && app.hoverAt" in line]
        self.assertEqual(found, [], "use a TapArea and its `hovering`")


if __name__ == "__main__":
    unittest.main()
