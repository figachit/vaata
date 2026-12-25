"""Runs the app on a made-up library in a window nobody sees, for scripts/bench.py and scripts/layout-audit.py.

The library: small clips, each with its own .nfo and pictures, so every title has a cover, a backdrop and a text without
the network. The app gets its own HOME, and draws on the GPU in a nested kwin_wayland with no screen, so it neither
touches the desktop nor loses the focus to it. Kept in ~/.cache/vaata-testapp between runs.
"""

import os
import random
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "vaata-testapp"
VERSION = "2"  # raise it when the library made below changes
WORDS = ("Night Silver Harbor Quiet Last Winter Paper Golden Empty River Broken Summer Hidden Long Distant Iron Little "
         "Strange Burning Second").split()
NOUNS = "Road Garden Letter House Train Song Mirror Island Witness Season Machine Door Horizon Stranger Dream".split()
# Sorted first in every list, so a script finds them without searching.
LONG = "Absurdly Long and Winding Adventures of a Person Whose Title Never Seems to End Properly"
TRACK = "Some.Movie.2020.1080p.BluRay.DDP5.1.x264-ANEXTRAORDINARILYLONGRELEASEGROUP"


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *args], check=True)


def link(source, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    os.link(source, target)


def nfo(kind, title, year, number):
    plot = "Two people meet by chance and find out that nothing in their town is what it seems. " * (1 + number % 6)
    genres = "".join(f"<genre>{g}</genre>" for g in ["Drama", "Mystery", "Adventure", "Comedy"][: 1 + number % 4])
    return (f"<{kind}><title>{title}</title><year>{year}</year><rating>{5 + number % 50 / 10}</rating>"
            f"<runtime>{80 + number % 80}</runtime><plot>{plot}</plot>{genres}</{kind}>")


def library(movies, shows):
    """The folder of a library with that many movies and shows, made on first use."""
    out = CACHE / f"library-{VERSION}-{movies}-{shows}"
    if out.exists():
        return out
    work = out.with_suffix(".part")
    shutil.rmtree(work, ignore_errors=True)
    parts = work / ".parts"
    parts.mkdir(parents=True)
    ffmpeg("-f", "lavfi", "-i", "color=black:s=320x180:r=5:d=600", "-f", "lavfi", "-i", "anullsrc=d=600", "-c:v", "libx264",
           "-c:a", "aac", "-b:a", "8k", "-metadata:s:a:0", "language=eng", "-metadata:s:a:0", f"title={TRACK}", str(parts / "clip.mkv"))
    # Soft gradients with some grain: about the size and the decoding cost of real covers.
    for name, size, count in (("poster", "780x1170", 40), ("fanart", "1920x1080", 20)):
        for i in range(count):
            ffmpeg("-f", "lavfi", "-i", f"gradients=s={size}:n=4:seed={i + 1}:d=1,noise=alls=12", "-frames:v", "1", "-q:v", "4",
                   str(parts / f"{name}{i}.jpg"))
    rng = random.Random(1)

    def pictures(folder, i):
        link(parts / f"poster{i % 40}.jpg", folder / "poster.jpg")
        link(parts / f"fanart{i % 20}.jpg", folder / "fanart.jpg")

    for i in range(movies):
        title = LONG if i == 0 else f"{rng.choice(WORDS)} {rng.choice(NOUNS)} {i}"
        year = 1950 + i % 75
        folder = work / "Movies" / f"{title} ({year})"
        link(parts / "clip.mkv", folder / f"{title} ({year}).mkv")
        (folder / "movie.nfo").write_text(nfo("movie", title, year, i))
        pictures(folder, i)
    for i in range(shows):
        title = LONG + " Show" if i == 0 else f"{rng.choice(WORDS)} {rng.choice(NOUNS)} Show {i}"
        folder = work / "Shows" / title
        for season in (1, 2):
            for episode in range(1, 6):
                link(parts / "clip.mkv", folder / f"Season {season}" / f"{title} S0{season}E0{episode}.mkv")
        (folder / "tvshow.nfo").write_text(nfo("tvshow", title, 2000 + i % 25, i))
        pictures(folder, i)
    work.rename(out)
    return out


class App:
    """The app on its own profile. A profile is filled by the first run and kept, so later runs start as at home."""

    def __init__(self, binary, folder, settings=None, profile="profile", env=None):
        self.binary, self.folder = Path(binary).resolve(), folder
        self.home = CACHE / f"{profile}-{folder.name}"
        self.env = env or {}
        self.settings = {"ui/setupDone": "true", "ui/sounds": "false", **(settings or {})}

    def write_settings(self):
        groups = {}
        for key, value in self.settings.items():
            group, name = key.split("/")
            groups.setdefault(group, []).append(f"{name}={value}")
        text = "\n".join(f"[{g}]\n" + "\n".join(lines) for g, lines in groups.items())
        roots = f"[library]\nroots\\1\\path={self.folder}\nroots\\1\\kind=auto\nroots\\size=1\n"
        path = self.home / "config" / "vaata" / "Vaata.conf"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text + "\n" + roots)

    def run(self, script, size=(1280, 800), timeout=120):
        """Runs the script steps and gives what the app logged."""
        self.write_settings()
        env = {k: v for k, v in os.environ.items() if not k.startswith(("VAATA_", "QT_", "Steam"))}
        env.update(HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / "config"), XDG_DATA_HOME=str(self.home / "data"),
                   XDG_CACHE_HOME=str(self.home / "cache"), QT_FORCE_STDERR_LOGGING="1",
                   VAATA_TMDB_BASE="http://127.0.0.1:9/3", QT_LOGGING_RULES="kwin*=false")
        for var in ("DISPLAY", "WAYLAND_DISPLAY"):
            env.pop(var, None)
        log = self.home / "app.log"
        inner = self.home / "run.sh"
        inner.write_text(f'#!/bin/sh\nQT_QPA_PLATFORM=wayland exec "{self.binary}" --script "$VAATA_STEPS" >"{log}" 2>&1\n')
        inner.chmod(0o755)
        env.update(self.env, VAATA_STEPS=script)
        log.unlink(missing_ok=True)
        subprocess.run(["dbus-run-session", "--", "kwin_wayland", "--virtual", "--no-lockscreen", "--no-global-shortcuts",
                        "--socket", f"vaata-{os.getpid()}-{self.home.name}", "--width", str(size[0]), "--height", str(size[1]),
                        "--exit-with-session", str(inner)],
                       env=env, timeout=timeout, check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return log.read_text() if log.exists() else ""
