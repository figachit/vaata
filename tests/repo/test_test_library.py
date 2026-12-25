"""scripts/make-test-library.py: films as long as the real ones, in small files."""

import importlib.util
import shutil
import subprocess
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("make_test_library", REPO / "scripts" / "make-test-library.py")
library = importlib.util.module_from_spec(spec)
spec.loader.exec_module(library)


class TestLibrary(unittest.TestCase):
    def test_every_film_has_its_length(self):
        films = {**library.MOVIES, **library.MIXED, **library.FRAMING, **library.VERSIONS, **library.SECOND_DRIVE}
        missing = [name for name, extra in films.items()
                   if "Season" not in name and "Home Videos" not in name and not extra.get("minutes")]
        self.assertEqual(missing, [])

    def test_every_versions_folder_says_which_movie_it_is(self):
        folders = {name.split("/")[0] for name in {**library.VERSIONS, **library.SECOND_DRIVE} if "/" in name}
        self.assertEqual(folders, set(library.VERSION_NFO))

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "needs ffmpeg")
    def test_two_hours_in_a_small_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            def make(ext):
                path = Path(tmp) / ext / f"film.{ext}"
                path.parent.mkdir()
                library.video(path, "film", path.parent, 5, minutes=120)
                seconds = subprocess.run(
                    ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                    capture_output=True, text=True, check=True).stdout
                return ext, float(seconds), path.stat().st_size

            with ThreadPoolExecutor(3) as pool:
                for ext, seconds, size in pool.map(make, ("mkv", "mp4", "avi", "ts", "webm")):
                    with self.subTest(ext):
                        self.assertAlmostEqual(seconds, 7200, delta=72)
                        self.assertGreater(size, 64 * 1024)
                        self.assertLess(size, 2 * 1024 * 1024)
