import re
import unittest
from pathlib import Path

QML = Path(__file__).resolve().parents[2] / "qml"
MARK = "// own font:"
OBJECT = re.compile(r"(\w+)\s*\{")
ROLE_PROPS = re.compile(r"\bfont\.(pixelSize|pointSize|family|letterSpacing|capitalization)\s*:")


def objects(text):
    stack = []
    for n, line in enumerate(text.splitlines(), 1):
        code = line.split("//", 1)[0]
        yield n, line, stack[-1] if stack else ""
        for ch_at, ch in enumerate(code):
            if ch == "{":
                m = re.search(r"(\w+)\s*$", code[:ch_at])
                stack.append(m.group(1) if m else "")
            elif ch == "}" and stack:
                stack.pop()


class TextTest(unittest.TestCase):
    def test_text_is_a_label(self):
        found = []
        for p in sorted(QML.glob("*.qml")):
            if p.name == "Label.qml":
                continue
            text = p.read_text(encoding="utf-8")
            labels = {"Label", "CapText"} | set(re.findall(r"component\s+(\w+)\s*:\s*Label\b", text))
            for n, line, inside in objects(text):
                code = line.split("//", 1)[0]
                if re.search(r"(?<![\w.])Text\s*\{", code) and MARK not in line:
                    found.append(f"{p.name}:{n}: a plain Text: use Label {{ role: ... }}")
                if ROLE_PROPS.search(code) and inside in labels and MARK not in line:
                    found.append(f"{p.name}:{n}: {line.strip()}: set by the role (or `upper: true`)")
        self.assertEqual(found, [], f"\n".join(found) + f"\nA font of its own? Say why: `{MARK} <why>`.")


if __name__ == "__main__":
    unittest.main()
