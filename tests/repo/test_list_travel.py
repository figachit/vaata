"""A list's glide to the focused item travels, so it is cut with Reduce motion (DESIGN.md, Reduce motion): lists that
follow focus are FocusLists, and any other highlightMoveDuration goes through Theme.move() or is 0."""
import re
import unittest
from pathlib import Path

QML = Path(__file__).resolve().parents[2] / "qml"
SETTING = re.compile(r"^\s*highlightMoveDuration\s*:\s*(.+)$")


class ListTravelTest(unittest.TestCase):
    def test_travel_follows_reduce_motion(self):
        found = []
        for path in sorted(QML.glob("*.qml")):
            if path.name == "FocusList.qml":
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                m = SETTING.match(line)
                if m and not (m.group(1).startswith("Theme.move(") or m.group(1).strip() == "0"):
                    found.append(f"{path.name}:{number}: {line.strip()}")
        self.assertEqual(found, [], "use a FocusList (travel:) or Theme.move()")


if __name__ == "__main__":
    unittest.main()
