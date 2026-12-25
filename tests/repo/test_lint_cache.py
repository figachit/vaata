"""scripts/lint_cache.py: a file is due again when it, or a repo header it includes (however deep), changes."""
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SPEC = importlib.util.spec_from_file_location("lint_cache", Path(__file__).resolve().parents[2] / "scripts" / "lint_cache.py")
lint_cache = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(lint_cache)


class LintCacheTest(unittest.TestCase):
    def keys(self, root, tool="tidy"):
        (root / "build").mkdir(exist_ok=True)
        (root / "build" / "compile_commands.json").write_text(json.dumps([{"file": str(root / "a.cpp"), "command": "c++ a.cpp"}]))
        with mock.patch.object(lint_cache, "repo_sources", return_value={"deep.h": ["deep.h"], "mid.h": ["mid.h"]}), \
                mock.patch.object(lint_cache, "settings", return_value="s"):
            return lint_cache.keys(tool, "build", ["a.cpp"])["a.cpp"]

    def test_key_follows_the_includes_all_the_way_down(self):
        with tempfile.TemporaryDirectory() as d:
            root, cwd = Path(d), os.getcwd()
            os.chdir(root)
            try:
                (root / "a.cpp").write_text('#include "mid.h"\n')
                (root / "mid.h").write_text('#include "core/deep.h"\n')
                (root / "deep.h").write_text("int x;\n")
                before = self.keys(root)
                self.assertEqual(before, self.keys(root))
                (root / "deep.h").write_text("int y;\n")
                self.assertNotEqual(before, self.keys(root))
            finally:
                os.chdir(cwd)

    def test_tidy_without_the_analyzer_has_markers_of_its_own(self):
        with tempfile.TemporaryDirectory() as d:
            root, cwd = Path(d), os.getcwd()
            os.chdir(root)
            try:
                (root / "a.cpp").write_text("int x;\n")
                self.assertNotEqual(self.keys(root), self.keys(root, "tidy-lite"))
            finally:
                os.chdir(cwd)


if __name__ == "__main__":
    unittest.main()
