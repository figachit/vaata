import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
CLANG_FORMAT = '#!/bin/sh\n[ "$1" = --version ] && echo "clang-format version 23.1.5" || printf "%s\\n" "$@"\n'
CLAZY = '#!/bin/sh\n[ "$1" = --version ] && exit\n[ -n "$CLEAN" ] && exit\nfor f; do :; done\necho "warning: $f"\n'


@unittest.skipIf(sys.platform == "win32", "the checks run on Linux")
class LintFilesTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.write(".gitignore", "build/\nbin/\nignored/\n")
        for name in ("check.sh", "lint_cache.py", "affected_cpp.py"):
            self.write(f"scripts/{name}", (SCRIPTS / name).read_text())
        for name, text in (("clang-format", CLANG_FORMAT), ("clazy-standalone", CLAZY)):
            self.write(f"bin/{name}", text).chmod(0o755)
        self.write("build/CMakeCache.txt", "")
        self.write("build/compile_commands.json", json.dumps([]))
        self.write("src/old.cpp", "")
        self.write("src/edited.cpp", "")
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "base")
        self.git("tag", "base")

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@invalid", "-c", "commit.gpgsign=false", *args],
                       cwd=self.root, check=True, capture_output=True)

    def check(self, what, **env):
        env = {**os.environ, "PATH": f"{self.root / 'bin'}:{os.environ['PATH']}", "BUILD": "build", "TIDY_BASE": "", **env}
        out = subprocess.run([shutil.which("bash"), "scripts/check.sh", what], cwd=self.root, env=env, capture_output=True,
                             text=True).stdout
        return sorted(word for word in out.split() if word.startswith("src/"))

    def test_a_file_not_added_to_git_is_checked(self):
        self.write("src/new.cpp", "")
        self.write("src/new.h", "")
        self.write("ignored/src/x.cpp", "")
        self.assertEqual(self.check("format"), ["src/edited.cpp", "src/new.cpp", "src/new.h", "src/old.cpp"])
        self.assertEqual(self.check("clazy"), ["src/edited.cpp", "src/new.cpp", "src/old.cpp"])

    def test_since_a_base_what_is_not_committed_counts_too(self):
        self.write("src/committed.cpp", "")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "more")
        self.write("src/edited.cpp", "int x;")
        self.write("src/new.h", "")
        self.write("src/new.cpp", '#include "new.h"')
        self.assertEqual(self.check("clazy", TIDY_BASE="base"), ["src/committed.cpp", "src/edited.cpp", "src/new.cpp"])
        self.assertEqual(len(self.check("clazy", TIDY_BASE="unknown")), 4)

    def test_a_changed_new_header_is_not_remembered_as_clean(self):
        self.write("src/new.h", "")
        self.write("src/edited.cpp", '#include "new.h"')
        self.check("clazy", CLEAN="1")
        self.assertEqual(self.check("clazy"), [])
        self.write("src/new.h", "int x;")
        self.assertEqual(self.check("clazy"), ["src/edited.cpp"])


if __name__ == "__main__":
    unittest.main()
