"""scripts/affected_cpp.py: a changed header reaches the .cpp files that include it, through other headers too."""
import importlib.util
import tempfile
import unittest
from pathlib import Path

SPEC = importlib.util.spec_from_file_location("affected_cpp", Path(__file__).resolve().parents[2] / "scripts" / "affected_cpp.py")
affected_cpp = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(affected_cpp)


class AffectedCppTest(unittest.TestCase):
    def test_follows_includes_through_headers(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "a.h").write_text("")
            (root / "b.h").write_text('#include "core/a.h"\n')  # a path form: matched by file name
            (root / "uses_b.cpp").write_text('#include "b.h"\n')
            (root / "uses_a.cpp").write_text('#include "a.h"\n')
            (root / "alone.cpp").write_text('#include <vector>\n#include "other.h"\n')
            files = sorted(root.iterdir())
            self.assertEqual([Path(p).name for p in affected_cpp.affected(["x/a.h"], files)], ["uses_a.cpp", "uses_b.cpp"])
            self.assertEqual([Path(p).name for p in affected_cpp.affected(["b.h"], files)], ["uses_b.cpp"])
            self.assertEqual(affected_cpp.affected(["unknown.h"], files), [])


if __name__ == "__main__":
    unittest.main()
