import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# Off the UI thread, or before there is one. Backup.cpp only reads there.
MAY = {"SettingsFile.cpp", "SteamArtwork.cpp", "Backup.cpp"}
CPP = re.compile(r"\bQSettings(\s+\w+|\(\)\.(?!fileName))")
QML = re.compile(r"^\s*import (QtCore|Qt\.labs\.settings)\b")


class SettingsSavesTest(unittest.TestCase):
    def test_settings_are_saved_in_the_background(self):
        files = [(p, CPP) for p in ROOT.glob("src/**/*.[ch]*") if p.name not in MAY] + [(p, QML) for p in ROOT.glob("qml/**/*.qml")]
        found = [f"{p.relative_to(ROOT)}:{n}: {line.strip()}" for p, rule in sorted(files, key=lambda f: f[0])
                 for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1) if rule.search(line.split("//")[0])]
        self.assertEqual(found, [], "QSettings waits for the disk: use AppSettings")


if __name__ == "__main__":
    unittest.main()
