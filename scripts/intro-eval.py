#!/usr/bin/env python3
"""Scores the intro and credits finder against episodes whose true times are known. Local only.

    scripts/intro-eval.py labels.csv [more.csv]     score; exits 1 when anything would skip real content
    scripts/intro-eval.py --vaata path/to/vaata     default: build/dev/vaata
    scripts/intro-eval.py --chapters DIR...         labels from files whose chapters are named Intro or Credits

labels.csv: file,intro_start,intro_end,credits_start,credits_end in seconds. "none": there is none; empty: not known.
A wrong skip is what loses trust, so it is counted apart from a miss.
"""
import argparse
import csv
import json
import os
import re
import subprocess
import sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
TOL = 2.0
NEIGHBOURS = 3
VIDEO = {".mkv", ".mp4", ".m4v", ".avi", ".ts", ".webm", ".mov"}
# As the player reads them (qml/SkipIntroButton.qml, qml/Player.qml), without recaps.
INTRO_CHAPTER = re.compile(r"^(intro|opening|op)\b", re.I)
CREDITS_CHAPTER = re.compile(r"credit|ending|outro|^ed\b|end titles|титры", re.I)


def classify(kind, truth, found):
    if truth is None:
        return "ok" if found is None else "wrong"
    if found is None:
        return "missed"
    if kind == "intro":
        if found[1] > truth[1] + TOL or found[0] < truth[0] - TOL:
            return "wrong"
        if found[1] < truth[1] - TOL:
            return "short"
    elif found[0] < truth[0] - TOL:
        return "wrong"
    return "late" if found[0] > truth[0] + TOL else "ok"


def parse(line):
    m = re.search(r": intro (none|[\d.]+-[\d.]+), credits (none|[\d.]+-[\d.]+)$", line.strip())
    if not m:
        raise ValueError(f"not a result: {line!r}")
    return tuple(None if g == "none" else tuple(map(float, g.split("-"))) for g in m.groups())


def nearest(path):
    files = sorted(p for p in path.parent.iterdir() if p.suffix.lower() in VIDEO)
    i = files.index(path)
    return sorted((p for p in files if p != path), key=lambda p: abs(files.index(p) - i))[:NEIGHBOURS]


def cell(row, start, end):
    a, b = row.get(start, "").strip(), row.get(end, "").strip()
    if a == "none":
        return None
    return (float(a), float(b)) if a and b else "unknown"


def labels(paths):
    out = []
    for p in paths:
        with open(p, newline="", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                out.append((Path(p).parent / row["file"], cell(row, "intro_start", "intro_end"),
                            cell(row, "credits_start", "credits_end")))
    return out


def find(vaata, path):
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen")
    run = subprocess.run([vaata, "--find-intros", path, *nearest(path)], capture_output=True, text=True, env=env,
                         timeout=600)
    first = next((l for l in run.stdout.splitlines() if l.startswith(f"{path}: ")), None)
    if run.returncode or first is None:
        raise RuntimeError(f"{path}: {run.stderr.strip() or 'no result'}")
    return parse(first)


def chapters(dirs):
    w = csv.writer(sys.stdout)
    w.writerow(["file", "intro_start", "intro_end", "credits_start", "credits_end"])
    for d in dirs:
        for p in sorted(Path(d).rglob("*")):
            if p.suffix.lower() not in VIDEO:
                continue
            probe = subprocess.run(["ffprobe", "-v", "error", "-show_chapters", "-of", "json", p],
                                   capture_output=True, text=True)
            marks = json.loads(probe.stdout or "{}").get("chapters", [])
            named = lambda rx: next(((float(c["start_time"]), float(c["end_time"])) for c in marks
                                     if rx.search(c.get("tags", {}).get("title", ""))), None)
            intro, credits = named(INTRO_CHAPTER), named(CREDITS_CHAPTER)
            if intro or credits:
                w.writerow([p.resolve(), *(intro or ("", "")), *(credits or ("", ""))])


def main():
    cli = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    cli.add_argument("files", nargs="+", help="labels CSVs, or folders with --chapters")
    cli.add_argument("--vaata", default=REPO / "build" / "dev" / "vaata")
    cli.add_argument("--chapters", action="store_true", help="print labels from chapter names instead of scoring")
    opts = cli.parse_args()
    if opts.chapters:
        return chapters(opts.files)

    episodes = labels(opts.files)
    with ThreadPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        results = list(pool.map(lambda e: find(opts.vaata, e[0]), episodes))
    totals = {"intro": Counter(), "credits": Counter()}
    for (path, *truths), founds in zip(episodes, results):
        verdicts = []
        for kind, truth, found in zip(("intro", "credits"), truths, founds):
            if truth == "unknown":
                continue
            v = classify(kind, truth, found)
            totals[kind][v] += 1
            show = "none" if found is None else f"{found[0]:.1f}-{found[1]:.1f}"
            want = "none" if truth is None else f"{truth[0]:.1f}-{truth[1]:.1f}"
            verdicts.append(f"{kind} {v.upper() if v == 'wrong' else v} ({show}, true {want})")
        print(f"{path.name}: " + "; ".join(verdicts))
    print()
    for kind, c in totals.items():
        print(f"{kind}: " + ", ".join(f"{k} {c[k]}" for k in ("ok", "late", "short", "missed", "wrong")))
    return 1 if any(c["wrong"] for c in totals.values()) else 0


if __name__ == "__main__":
    sys.exit(main())
