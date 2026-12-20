"""Every picture on screen is a Picture (qml/Picture.qml), so all of them load the same way: whole-pixel sizes, the old
picture kept while a new size decodes, the start-up wait, the keeper. A plain Image is only for a copy decoded ahead
that is never on screen, and says so on its line."""
import re
import unittest
from pathlib import Path

QML = Path(__file__).resolve().parents[2] / "qml"
IMAGE = re.compile(r"(?<![\w.])Image\s*\{")


class PicturesTest(unittest.TestCase):
    def test_no_plain_image_on_screen(self):
        found = []
        for path in sorted(QML.glob("*.qml")):
            if path.name == "Picture.qml":
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if IMAGE.search(line) and "never on screen" not in line:
                    found.append(f"{path.name}:{number}: {line.strip()}")
        self.assertEqual(found, [], "use Picture for a picture on screen (or mark a decode-ahead copy '// never on screen')")


if __name__ == "__main__":
    unittest.main()
