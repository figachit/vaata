import importlib.util
import sys
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
sys.path.insert(0, str(SCRIPTS))
SPEC = importlib.util.spec_from_file_location("soak", SCRIPTS / "soak.py")
soak = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(soak)


class SoakTest(unittest.TestCase):
    def test_caches_that_fill_first_are_fine(self):
        self.assertFalse(soak.verdict([200, 260, 300, 310, 312, 309, 311, 313, 310])[1])

    def test_steady_growth_is_not(self):
        self.assertEqual(soak.verdict([200 + 10 * i for i in range(9)]), (30, True))

    def test_memory_is_split_by_kind(self):
        smaps = "".join(f"7f00-7f01 r--p 00000000 00:1c 42   {name}\nRss: 9999 kB\nPss: {mb * 1024} kB\nPss_Dirty: 9999 kB\n"
                        f"VmFlags: rd mr\n" for name, mb in (
                            ("[heap]", 100), ("", 20), ("/memfd:JSGCHeap:QtQml (deleted)", 7), ("/usr/lib/libQt6Quick.so.6.11.1", 5),
                            ("/usr/lib/libgallium-26.3.3.so", 4), ("/usr/lib/libmpv.so.2", 3), ("/usr/share/fonts/My Font.ttf", 2),
                            ("/opt/vaata", 1)))
        self.assertEqual(soak.kinds(smaps, []), {
            "app data": 120, "QML": 7, "Qt": 5, "graphics driver": 4, "libraries": 3, "fonts": 2, "other files": 1,
            "graphics memory": 0})

    def test_graphics_memory_is_counted_once_per_client(self):
        def fd(client, size):
            return f"pos:\t0\ndrm-client-id:\t{client}\ndrm-total-gtt:\t900 MiB\ndrm-resident-gtt:\t{size}\ndrm-resident-vram0:\t0\n"
        fds = [fd(1, "2048 KiB"), fd(1, "2048 KiB"), fd(2, "3 MiB"), fd(3, "1048576"), "pos:\t0\n"]
        self.assertEqual(soak.kinds("", fds)["graphics memory"], 6)


if __name__ == "__main__":
    unittest.main()
