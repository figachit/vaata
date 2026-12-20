"""Durations and corner radii in the QML come from Theme's scales (Theme.dur, Theme.shape), not loose numbers."""
import re
import unittest
from pathlib import Path

QML = Path(__file__).resolve().parents[2] / "qml"

# A number of milliseconds in an animation, or handed to Theme.move(). Only where a property starts (not a ternary's
# `.duration : 0`), and not 0, which means "at once".
DURATION = re.compile(r"(?:(?:^|[{;])\s*(?:duration|highlightMoveDuration)\s*:|Theme\.move\()[^;}\n]*?(?<![\w.])[1-9]\d*(?![\w.])")
# A corner radius given in pixels.
RADIUS = re.compile(r"\bradius\s*:\s*(?:Theme\.px\(\s*[\d.]+\s*\)|[1-9]\d*\b)")

# Deliberate ones: "file:text in the line" -> reason.
ALLOWED = {
    "UpNextCard.qml:duration: 15000": "the Up next countdown: a length of time the person waits, not a motion",
}


def loose(pattern):
    """Lines of qml/*.qml (Theme.qml, where the scales are defined, aside) that match and are not allowed."""
    found = []
    for path in sorted(QML.glob("*.qml")):
        if path.name == "Theme.qml":
            continue
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if not pattern.search(line):
                continue
            if any(path.name == key.split(":", 1)[0] and key.split(":", 1)[1] in line for key in ALLOWED):
                continue
            found.append(f"{path.name}:{number}: {line.strip()}")
    return found


def dur_names():
    """The names Theme.dur defines."""
    theme = (QML / "Theme.qml").read_text(encoding="utf-8")
    table = re.search(r"property var dur:\s*\(\{([^}]*)\}\)", theme).group(1)
    return set(re.findall(r"(\w+)\s*:", table))


class LooseValuesTest(unittest.TestCase):
    def test_every_dur_name_is_defined(self):
        """An unknown name is `undefined`: an instant animation and no error."""
        names = dur_names()
        unknown = [f"{p.name}:{n}: Theme.dur.{m}"
                   for p in sorted(QML.glob("*.qml"))
                   for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1)
                   for m in re.findall(r"Theme\.dur\.(\w+)", line) if m not in names]
        self.assertEqual(unknown, [], f"Theme.dur has {sorted(names)}")

    def test_durations_come_from_the_scale(self):
        self.assertEqual(loose(DURATION), [], "use Theme.dur.<short|medium|long|longer|extraLong|spin|pulse>")

    def test_radii_come_from_the_scale(self):
        self.assertEqual(loose(RADIUS), [], "use Theme.shape.<xs|sm|md|lg>, or height / 2 for a pill")

    def test_the_patterns_catch_what_they_are_for(self):
        for line in ("duration: 200", "NumberAnimation { duration: 90 }", "duration: Theme.move(150)",
                     "highlightMoveDuration: Theme.move(150)", "readonly property int outMs: Theme.move(100)",
                     "duration: Theme.move(root.tipShown ? 160 : 80)", "PauseAnimation { duration: Theme.reduceMotion ? 0 : 60 }"):
            self.assertRegex(line, DURATION)
        for line in ("radius: Theme.px(14)", "radius: Theme.px(3)", "radius: 6"):
            self.assertRegex(line, RADIUS)
        for line in ("duration: Theme.dur.medium", "duration: Theme.move(Theme.dur.long)", "duration: Theme.anim",
                     "readonly property real dur: osd.mpv ? osd.mpv.duration : 0", "highlightMoveDuration: 0"):
            self.assertNotRegex(line, DURATION)
        for line in ("radius: height / 2", "radius: Theme.shape.md", "radius: 0", "radius: parent.radius"):
            self.assertNotRegex(line, RADIUS)


if __name__ == "__main__":
    unittest.main()
