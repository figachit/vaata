#!/usr/bin/env python3
"""Make a dummy video library for trying the app by hand.

    scripts/make-test-library.py                  into testdata/library (ignored by git)
    scripts/make-test-library.py --seconds 60     longer sound and motion
    scripts/make-test-library.py --out DIR

Every video is a generated test card with its own path, a running clock and its
list of tracks drawn on it. The titles are real, so TMDB can match them, and a film
has its real length (after the first seconds, one frame in ten seconds: a two-hour
file stays under 1 MB), as a file much shorter than its film isn't matched. Needs
ffmpeg with libx264 and drawtext. A run replaces what the last one made.
"""

import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MARKER = ".test-library"  # only a folder holding this file is ever deleted

# (ISO 639-2 code, track name, tone in Hz): each audio track sounds different.
ENG = ("eng", "English", 440)
FRE = ("fre", "French", 660)
JPN = ("jpn", "Japanese", 880)
RUS = ("rus", "Russian", 330)
COMMENTARY = ("eng", "Commentary", 220)

# Movies root. Path -> extra arguments of video().
MOVIES = {
    # Several audio tracks, embedded subtitles and chapters.
    "The Matrix (1999)/The Matrix (1999).mkv": dict(minutes=136, audio=[ENG, FRE, COMMENTARY], subs=[ENG, FRE], chapters=True),
    "Your Name (2016) [Dual Audio]/Your.Name.2016.1080p.BluRay.mkv": dict(minutes=106, audio=[JPN, ENG], subs=[ENG]),
    # The folder name is cleaner than the file name.
    "Casino (1995)/casino.1080p.mkv": dict(minutes=179),
    # Release-style names and numbers that are part of the title.
    "Snatch.2000.1080p.BluRay.x264-GROUP.mkv": dict(minutes=103),
    "8.Mile.2002.2160p.UHD.mkv": dict(minutes=111),
    "Ms.45.1981.mkv": dict(minutes=81),
    "Klaus (2019).mkv": dict(minutes=97),
    "Miami.Vice.2006.WEB-DL.mp4": dict(minutes=132),
    "Mulholland.Drive.2001_by.Atropos.mkv": dict(minutes=147),
    # Cyrillic, transliterated and bracketed alternate titles.
    "Брат (1997).mkv": dict(minutes=95, audio=[RUS], subs=[ENG]),
    "12 stulev (1971).avi": dict(minutes=161, audio=[RUS]),
    "Heart of a Dog [Собачье сердце] (1988).mkv": dict(minutes=136, audio=[RUS]),
    # One movie split over files.
    "Das.Boot.1981.CD1.avi": dict(minutes=75),
    "Das.Boot.1981.CD2.avi": dict(minutes=74),
    "The Hateful Eight (2015)/The Hateful Eight - 1.mkv": dict(minutes=84),
    "The Hateful Eight (2015)/The Hateful Eight - 2.mkv": dict(minutes=84),
    # Other containers.
    "Frank (2014).m4v": dict(minutes=95),
    "Climax (2018).mov": dict(minutes=97),
    "Flow (2024).webm": dict(minutes=85),
    "Drive (2011).ts": dict(minutes=100),
    # Local metadata and subtitles next to the video (see sidecars()).
    "Perfect Days (2023)/Perfect Days (2023).mp4": dict(minutes=124),
    "Oldboy (2003)/Oldboy (2003).mkv": dict(minutes=120),
    "Reservoir Dogs (1992)/Reservoir Dogs (1992).mkv": dict(minutes=99),
    "Once Upon a Time in Hollywood (2019)/Once Upon a Time in Hollywood (2019).mkv": dict(minutes=162),
}
# Short clips named like long films: they belong in Other, unidentified.
CLIPS = {
    "Heat.mp4": dict(minutes=2),
    "Alien.mp4": dict(minutes=3),
}
MOVIES.update(CLIPS)
# As short, but a year and release tags say it is the film or a part of it.
MOVIES["Aliens.1986.1080p.mkv"] = dict(minutes=20)
# A name without a year: the film, and the short film (1984) rather than the feature of that name (2012).
MOVIES.update({"Gilda.mkv": dict(minutes=110), "Frankenweenie.mkv": dict(minutes=29)})
# Plainly named movies.
MOVIES.update({f"{name}.mkv": dict(minutes=minutes) for name, minutes in (
    ("A Bronx Tale (1993)", 121),
    ("American Beauty (1999)", 122),
    ("Apocalypto (2006)", 138),
    ("Bad Santa (2003)", 92),
    ("Blow Out (1981)", 108),
    ("Bronson (2008)", 92),
    ("City of God (2002)", 129),
    ("Curdled (1996)", 88),
    ("Death Proof (2007)", 113),
    ("Fantastic Mr. Fox (2009)", 87),
    ("Ferris Bueller's Day Off (1986)", 103),
    ("Four Rooms (1995)", 98),
    ("Funny Games (2007)", 111),
    ("Gran Torino (2008)", 116),
    ("Jurassic Park (1993)", 127),
    ("Licorice Pizza (2021)", 133),
    ("Lock, Stock and Two Smoking Barrels (1998)", 105),
    ("Lost Highway (1997)", 134),
    ("Mimic (1997)", 105),
    ("My Cousin Vinny (1992)", 119),
    ("PK (2014)", 153),
    ("Revolver (2005)", 111),
    ("RocknRolla (2008)", 114),
    ("Rushmore (1998)", 93),
    ("Sin City (2005)", 124),
    ("Strange Darling (2023)", 97),
    ("The Lord of the Rings The Fellowship of the Ring (2001)", 179),
    ("The Lunchbox (2013)", 104),
    ("The Man Who Wasn't There (2001)", 116),
    ("The Mask (1994)", 101),
    ("The Warriors (1979)", 94),
    ("Thief (1981)", 123),
    ("Up in Smoke (1978)", 86),
)})

# TV root.
TV = {
    "Better Call Saul/Season 1/Better.Call.Saul.S01E01.720p.mkv": dict(audio=[ENG, FRE], subs=[ENG, FRE]),
    "Better Call Saul/Season 1/Better.Call.Saul.S01E02.720p.mkv": dict(audio=[ENG, FRE], subs=[ENG, FRE]),
    "Better Call Saul/Season 1/Better.Call.Saul.S01E03.720p.mkv": dict(audio=[ENG, FRE], subs=[ENG, FRE]),
    "Better Call Saul/Season 2/Better.Call.Saul.S02E01.720p.mkv": {},
    "The Office (US)/Season 02/The Office (US) - 2x01 - The Dundies.mp4": {},
    "The Office (US)/Season 02/The Office (US) - 2x02 - Sexual Harassment.mp4": {},
    "Severance.S01.1080p.WEB/Severance.S01E01.1080p.WEB.mkv": {},
    "Severance.S01.1080p.WEB/Severance.S01E02.1080p.WEB.mkv": {},
    "How to Make It in America/Season 1/How to Make It in America S01E01-E02.mkv": {},
    "How to Make It in America/Season 1/How to Make It in America S01E03.mkv": {},
    "Mad Men (2007)/Specials/Mad Men S00E01.mkv": {},
    "Mad Men (2007)/Season 1/Mad Men S01E01.mkv": {},
    "Fargo/Season 1/Fargo Season 1 Episode 1.mp4": {},
    "Cowboy Bebop/[Group] Cowboy Bebop - 01 [1080p].mkv": dict(audio=[JPN, ENG], subs=[ENG]),
    "Cowboy Bebop/[Group] Cowboy Bebop - 02 [1080p].mkv": dict(audio=[JPN, ENG], subs=[ENG]),
    # A numbered collection without episode markers.
    "The Pink Panther Show/001_The.Pink.Phink.avi": {},
    "The Pink Panther Show/002_Pink.Pajamas.avi": {},
    "The Pink Panther Show/003_We.Give.Pink.Stamps.avi": {},
    # An episode lying loose in the root.
    "Chernobyl.S01E01.mkv": {},
}

# A root of the "auto" kind: movies, series and home videos together.
MIXED = {
    "Green Book (2018).mkv": dict(minutes=130),
    "Dark/Season 1/Dark.S01E01.mkv": dict(audio=[("ger", "German", 550), ENG], subs=[ENG]),
    "Home Videos/Birthday party.mp4": {},
    "Home Videos/Trip to the sea.mp4": {},
}


def shaped(picture, note, **extra):
    """A clip for trying Fit and Fill. picture: the size of the picture. frame: the size of the video, when
    black borders surround the picture inside it."""
    return dict(picture=picture, note=note, **extra)


# Framing root: shapes that don't match the screen, and black borders that are part of the video.
FRAMING = {
    "Rear Window (1954).mkv": shaped((480, 360), "4:3", minutes=113),
    "Django Unchained (2012).mkv": shaped((860, 360), "2.39:1, very wide", minutes=165),
    "Apocalypse Now (1979).mkv": shaped((848, 360), "2.35:1, wide", minutes=147),
    "Office Space (1999).mkv": shaped((666, 360), "1.85:1", minutes=90),
    "Moonrise Kingdom (2012).mkv": shaped((576, 360), "16:10, matches the Steam Deck", minutes=94),
    "Bound (1996).mkv": shaped((202, 360), "9:16, upright", minutes=105),
    "The Departed (2006).mkv": shaped((640, 268), "borders at top and bottom", frame=(640, 360), minutes=151),
    "Persepolis (2007).mkv": shaped((480, 360), "borders left and right", frame=(640, 360), minutes=95),
    "Miracle Mile (1988).mkv": shaped((480, 270), "borders on all four sides", frame=(640, 360), minutes=88),
    "After Hours (1985).mkv": shaped((640, 360), "mostly dark, no borders", scene="dark", minutes=97),
    "First Blood (1982).mkv": shaped((640, 360), "borders in the first half only", scene="changing", minutes=93),
    # A series: the choice made on one episode should carry to the next.
    "Twin Peaks (1990)/Season 1/Twin Peaks S01E01.mkv": shaped((480, 360), "4:3"),
    "Twin Peaks (1990)/Season 1/Twin Peaks S01E02.mkv": shaped((480, 360), "borders left and right", frame=(640, 360)),
    "Twin Peaks (1990)/Season 1/Twin Peaks S01E03.mkv": shaped((640, 360), "16:9"),
}

# None of these may show up in the library.
IGNORED_VIDEOS = [
    "Movies/Casino (1995)/casino.sample.mkv",
    "Movies/Casino (1995)/Sample/casino.mkv",
    "Movies/Casino (1995)/Extras/Making of.mkv",
    "Movies/Casino (1995)/Trailers/Casino trailer.mkv",
    "Movies/Casino (1995)/Behind The Scenes/On set.mkv",
    "Movies/.hidden/Hidden Movie (2000).mkv",
]
IGNORED_FILES = [
    "Movies/notes.txt",
    "Movies/Casino (1995)/Casino (1995).torrent",
    "Movies/Downloading (1999).mkv.part",
    "TV/Better Call Saul/Season 1/desktop.ini",
]


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *map(str, args)], check=True)


def srt(path, name, seconds):
    """One cue per second that says which subtitle track is showing."""
    path.parent.mkdir(parents=True, exist_ok=True)
    cues = [
        f"{i + 1}\n{clock(i)},000 --> {clock(i)},900\n{name} subtitles, second {i + 1}\n" for i in range(seconds)
    ]
    path.write_text("\n".join(cues), encoding="utf-8")


def clock(s):
    return f"{s // 3600:02}:{s // 60 % 60:02}:{s % 60:02}"


def video(
    path, label, tmp, seconds, audio=(ENG,), subs=(), chapters=False, codec=None,
    picture=(640, 360), frame=None, note=None, scene=None, minutes=0,
):
    """minutes: the length of the whole file. After `seconds` the card and its clock go on without sound, at one frame in
    ten seconds, which adds next to nothing to its size."""
    total = max(seconds, minutes * 60)
    path.parent.mkdir(parents=True, exist_ok=True)
    width, height = picture
    lines = [label, ""]
    if note:  # framing clips: short lines, as some pictures are narrow
        lines = [path.stem, f"{(frame or picture)[0]}x{(frame or picture)[1]}", note, ""]
    lines += [f"Audio {i + 1}: {name}, {hz} Hz" for i, (_, name, hz) in enumerate(audio)]
    lines += [f"Subtitles {i + 1}: {name}" for i, (_, name, _) in enumerate(subs)]
    text = tmp / "label.txt"
    text.write_text("\n".join(lines), encoding="utf-8")

    box = "font=monospace:fontcolor=white:box=1:boxcolor=black@0.75:boxborderw=6"
    size, at = (10 if width < 300 else 14), "x=20:y=20"
    shapes = []
    if note:
        # The text stays in the middle, where Fill can't cut it off. A yellow line marks the picture's edges
        # and a square shows any stretching.
        at = "x=(w-tw)/2:y=(h-th)/2"
        side = min(width, height) * 3 // 4
        shapes = [
            f"drawbox=x=(iw-{side})/2:y=(ih-{side})/2:w={side}:h={side}:color=white:t=2",
            "drawbox=color=yellow:t=6",
        ]
    draw = shapes + [
        f"drawtext={box}:fontsize={size}:{at}:expansion=none:textfile={text}",
        f"drawtext={box}:fontsize={min(32, width // 10)}:x=(w-tw)/2:y=h-th-24:text='%{{pts\\:hms}}'",
    ]
    if scene == "dark":
        # Black with a small bright patch for most of the clip, which must not be taken for the picture.
        dark = f"enable='lt(t,{total * 0.6})'"
        draw += [
            f"drawbox=color=black:t=fill:{dark}",
            f"drawbox=x=iw/2-20:y=ih/2-20:w=40:h=40:color=white:t=fill:{dark}",
        ]
    if scene == "changing":
        first = f"color=black:t=fill:enable='lt(t,{total / 2})'"
        draw += [f"drawbox=x=0:y=0:w=iw:h=46:{first}", f"drawbox=x=0:y=ih-46:w=iw:h=46:{first}"]
    if frame:
        draw.append(f"pad={frame[0]}:{frame[1]}:(ow-iw)/2:(oh-ih)/2:black")
    draw = ",".join(draw + ["setsar=1"])
    bars = f"smptehdbars=size={width}x{height}"
    source = f"{bars}:rate=24:duration={seconds}"
    if total > seconds:
        source += f"[card];{bars}:rate=1/10:duration={total - seconds}[rest];[card][rest]concat"
    args = ["-f", "lavfi", "-i", source]
    for _, _, hz in audio:
        args += ["-f", "lavfi", "-i", f"sine=frequency={hz}:sample_rate=48000:duration={seconds}"]
    for i, (_, name, _) in enumerate(subs):
        srt(tmp / f"{i}.srt", name, seconds)
        args += ["-i", tmp / f"{i}.srt"]
    if chapters:
        meta = tmp / "chapters.txt"
        step = total * 1000 // 3
        meta.write_text(
            ";FFMETADATA1\n"
            + "".join(
                f"[CHAPTER]\nTIMEBASE=1/1000\nSTART={i * step}\nEND={(i + 1) * step}\ntitle=Chapter {i + 1}\n"
                for i in range(3)
            )
        )
        args += ["-i", meta, "-map_chapters", 1 + len(audio) + len(subs)]

    args += ["-map", "0:v"]
    for i in range(len(audio)):
        args += ["-map", f"{i + 1}:a"]
    for i in range(len(subs)):
        args += ["-map", f"{len(audio) + i + 1}:s"]
    for kind, tracks in (("a", audio), ("s", subs)):
        for i, (lang, name, _) in enumerate(tracks):
            args += [f"-metadata:s:{kind}:{i}", f"language={lang}", f"-metadata:s:{kind}:{i}", f"title={name}"]

    ext = path.suffix.lower()
    args += ["-vf", draw, "-pix_fmt", "yuv420p"]
    if codec:  # disc streams
        args += ["-c:v", codec, "-q:v", "5", "-c:a", "ac3", "-f", "dvd" if ext == ".vob" else "mpegts"]
    elif ext == ".webm":
        args += ["-c:v", "libvpx-vp9", "-b:v", "300k", "-deadline", "realtime", "-c:a", "libopus"]
    else:
        # A keyframe every second, so a seek anywhere shows that part of the clip.
        args += ["-c:v", "libx264", "-preset", "veryfast", "-g", "24", "-c:a", "aac"]
        if total > seconds:
            args += ["-crf", "30"]
        else:
            # A constant bit rate keeps each file over 64 KB, below which the app takes no content hash. (A long one is
            # over it anyway, and would be filled up to hundreds of MB.)
            args += ["-x264-params", "nal-hrd=cbr"]
            args += ["-b:v", "300k", "-minrate", "300k", "-maxrate", "300k", "-bufsize", "300k"]
    if total > seconds:
        # AVI has one frame rate for the whole file: more frames, so fewer keyframes.
        args += ["-r", "1", "-g", "240"] if ext == ".avi" else ["-fps_mode", "vfr"]
        if ext in (".mp4", ".m4v", ".mov"):
            args += ["-video_track_timescale", "24000"]
    if subs:
        args += ["-c:s", "mov_text" if ext in (".mp4", ".m4v", ".mov") else "srt"]
    ffmpeg(*args, path)


def picture(path, size, color):
    """Artwork found next to the videos: soft colour with film grain, named after its file, so it looks like a picture
    and can't be taken for one from TMDB."""
    width = int(size.split("x")[0])
    seed = sum(path.name.encode())
    ffmpeg("-f", "lavfi", "-i", f"gradients=s={size}:c0={color}:c1=0x101418:n=2:seed={seed}:speed=0:d=1,format=yuv420p,noise=alls=8:allf=t",
           "-vf", f"drawtext=font=monospace:fontcolor=white@0.85:fontsize={width // 24}:x=(w-tw)/2:y=h-th-{width // 12}"
           f":text='{path.name}'", "-frames:v", "1", "-q:v", "4", path)


def sidecar_files(movies, tv, seconds):
    days = movies / "Perfect Days (2023)"
    srt(days / "Perfect Days (2023).en.srt", "English external", seconds)
    srt(days / "Perfect Days (2023).fr.srt", "French external", seconds)
    (days / "Perfect Days (2023).de.ass").write_text(
        "[Script Info]\nScriptType: v4.00+\n\n[Events]\n"
        "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
        f"Dialogue: 0,0:00:00.00,{clock(seconds)[1:]}.00,Default,,0,0,0,,German external ASS subtitles\n",
        encoding="utf-8",
    )
    srt(movies / "Oldboy (2003)" / "Subs" / "Oldboy (2003).en.srt", "English from the Subs folder", seconds)

    dogs = movies / "Reservoir Dogs (1992)"
    (dogs / "movie.nfo").write_text(
        "<movie>\n  <title>Reservoir Dogs</title>\n  <year>1992</year>\n"
        "  <plot>Plot text read from movie.nfo.</plot>\n  <runtime>99</runtime>\n"
        '  <genre>Crime</genre>\n  <uniqueid type="tmdb">500</uniqueid>\n</movie>\n'
    )
    picture(dogs / "poster.jpg", "600x900", "darkorange")
    picture(dogs / "fanart.jpg", "1920x1080", "midnightblue")
    # An .nfo that is only a link.
    once = "Once Upon a Time in Hollywood (2019)"
    (movies / once / f"{once}.nfo").write_text("https://www.themoviedb.org/movie/466272\n")

    saul = tv / "Better Call Saul"
    (saul / "tvshow.nfo").write_text(
        "<tvshow>\n  <title>Better Call Saul</title>\n  <year>2015</year>\n"
        "  <plot>Plot text read from tvshow.nfo.</plot>\n</tvshow>\n"
    )
    picture(saul / "poster.jpg", "600x900", "darkgreen")
    first = saul / "Season 1" / "Better.Call.Saul.S01E01.720p"
    first.with_name(first.name + ".nfo").write_text(
        "<episodedetails>\n  <title>Uno (from nfo)</title>\n  <aired>2015-02-08</aired>\n</episodedetails>\n"
    )
    picture(first.with_name(first.name + "-thumb.jpg"), "640x360", "olive")


def discs(movies, tmp, seconds):
    """A DVD and a Blu-ray folder holding one stream each. Without the disc's index files they are for
    testing detection, not playback."""
    for stream, label in (
        ("High and Low (1963)/VIDEO_TS/VTS_01_1.VOB", "DVD folder"),
        ("Perfect Blue (1997)/BDMV/STREAM/00000.m2ts", "Blu-ray folder"),
    ):
        video(movies / stream, f"{label}: {stream}", tmp, seconds, codec="mpeg2video")


def main():
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("--out", type=Path, default=REPO / "testdata" / "library")
    cli.add_argument("--seconds", type=int, default=5, help="how long each clip has sound and full motion (default 5)")
    opts = cli.parse_args()
    if opts.seconds < 1:
        cli.error("--seconds must be at least 1")
    if not shutil.which("ffmpeg"):
        sys.exit("Needs ffmpeg.")

    out = opts.out.resolve()
    if out.exists() and any(out.iterdir()):
        if not (out / MARKER).is_file():
            sys.exit(f"{out} is not empty and was not made by this script. Choose another --out.")
        shutil.rmtree(out)
    out.mkdir(parents=True, exist_ok=True)
    (out / MARKER).write_text("Made by scripts/make-test-library.py, which replaces this folder.\n")

    roots = {"Movies": MOVIES, "TV": TV, "Mixed": MIXED, "Framing": FRAMING}
    jobs = [(f"{root}/{name}", extra) for root, files in roots.items() for name, extra in files.items()]
    jobs += [(name, {}) for name in IGNORED_VIDEOS]
    with tempfile.TemporaryDirectory() as tmp:
        for i, (name, extra) in enumerate(jobs, 1):
            print(f"[{i}/{len(jobs)}] {name}", flush=True)
            video(out / name, name, Path(tmp), opts.seconds, **extra)
        discs(out / "Movies", Path(tmp), opts.seconds)
    sidecar_files(out / "Movies", out / "TV", opts.seconds)
    for name in IGNORED_FILES:
        (out / name).write_text("The app must ignore this file.\n")

    print("\nDone. In the app, add these folders in Settings:")
    for root in roots:
        print(f"  {out / root}")


if __name__ == "__main__":
    main()
