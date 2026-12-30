#!/usr/bin/env python3
"""Uses the app for a long time, checks that its memory stops growing and shows which kind grew. Local only.

    scripts/soak.py                     20 minutes
    scripts/soak.py --minutes 120       longer finds slower leaks
    scripts/soak.py path/to/vaata       default: build/release/vaata

The first third fills the caches and isn't judged.
"""

import argparse
import json
import statistics
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import testapp

LIMIT = 15  # MB: more than rounds differ by on their own
ROUND_SECONDS = 49
ROUND = ("hold Right 1500; wait 1700; key Down; wait 500; key Down; wait 500; hold Down 3000; wait 3300; "
         + "key PageDown; wait 700; " * 3 + "key PageUp; wait 700; " * 3
         + "key Return; wait 1200; key Return; wait 5000; key F2; wait 600; key Escape; wait 400; key Escape; wait 1200; "
         "key Escape; wait 900; key F3; wait 500; key Down; key Return; wait 1500; key Return; wait 1200; key Escape; wait 900; "
         "key F3; wait 500; key Up; key Return; wait 1500; "
         "key /; wait 900; real n; wait 600; real i; wait 600; key Escape; wait 500; key Escape; wait 700; "
         "key F3; wait 400; key Down; key Down; key Down; key Return; wait 900; " + "key PageDown; wait 300; " * 7 + "key Escape; wait 900; "
         "key Escape; wait 700; key Escape; wait 1500; measure; wait 500; measured round; wait 1000")
# The first match wins. Pictures not yet on the graphics card are app data.
KINDS = (("QML", ("QtQml",)), ("fonts", (".ttf", ".otf", ".ttc", "/fontconfig/")),
         ("graphics driver", ("/dri/", "libgallium", "libLLVM", "libEGL", "libGL", "mesa")),
         ("Qt", ("libQt6", "/qt6/")), ("libraries", (".so",)))
UNITS = {"": 1 / 1024 ** 2, "KiB": 1 / 1024, "MiB": 1}


def kind_of(name):
    if not name or name.startswith("["):
        return "app data"
    return next((kind for kind, parts in KINDS if any(p in name for p in parts)), "other files")


def kinds(smaps, fdinfo):
    """MB of each kind, from the texts of /proc/PID/smaps and /proc/PID/fdinfo/*."""
    out = dict.fromkeys(["app data", *(kind for kind, _ in KINDS), "other files", "graphics memory"], 0)
    kind = None
    for line in smaps.splitlines():
        parts = line.split(None, 5)
        if not parts[0].endswith(":"):
            kind = kind_of(parts[5] if len(parts) > 5 else "")
        elif parts[0] == "Pss:":
            out[kind] += int(parts[1]) / 1024
    clients = {}  # several open files share one client, and each lists all of its memory
    for text in fdinfo:
        fields = dict(line.split(":", 1) for line in text.splitlines() if ":" in line)
        if "drm-client-id" in fields:
            sizes = [v.split() for k, v in fields.items() if k.startswith("drm-resident-")]
            clients[fields["drm-client-id"]] = sum(int(n) * UNITS["".join(unit)] for n, *unit in sizes)
    out["graphics memory"] = sum(clients.values())
    return {kind: round(mb, 1) for kind, mb in out.items()}


def snapshot(app):
    proc = Path("/proc") / (app.home / "pid").read_text().strip()
    fdinfo = []
    for file in (proc / "fdinfo").iterdir():
        try:
            fdinfo.append(file.read_text())
        except FileNotFoundError:
            pass  # closed meanwhile
    return kinds((proc / "smaps").read_text(), fdinfo)


def use(app, rounds):
    log = app.home / "app.log"
    log.unlink(missing_ok=True)
    seen = []
    with ThreadPoolExecutor(1) as pool:
        run = pool.submit(app.run, f"wait 4000; loop; {ROUND}; repeat {rounds}; quit",
                          timeout=rounds * ROUND_SECONDS * 2 + 60)
        while not run.done():
            time.sleep(0.2)
            try:
                if log.read_text().count("bench {") > len(seen):
                    seen.append(snapshot(app))
            except OSError:
                pass  # not started yet, or gone
        run.result()
    return seen


def verdict(memory):
    third = len(memory) // 3
    grown = statistics.median(memory[-third:]) - statistics.median(memory[third:2 * third])
    return round(grown, 1), grown > LIMIT


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("binary", nargs="?", default=testapp.ROOT / "build/release/vaata")
    parser.add_argument("--minutes", type=float, default=20)
    args = parser.parse_args()
    rounds = max(6, round(args.minutes * 60 / ROUND_SECONDS))

    app = testapp.App(args.binary, testapp.library(940, 60), {"ui/display": "close"}, profile="soak")
    if not (app.home / "data").exists():
        app.run("wait 20000; quit")  # fills the library first
    print(f"{rounds} rounds, about {rounds * ROUND_SECONDS / 60:.0f} minutes. The app's log: {app.home / 'app.log'}")
    seen = use(app, rounds)
    memory = [sum(r.values()) for r in seen]
    out = app.home / "soak.json"
    out.write_text(json.dumps(seen))
    print(f"MB after each round: {' '.join(f'{m:.0f}' for m in memory)}\nKept in {out}")
    if len(memory) < rounds:
        print(f"The app stopped after {len(memory)} of {rounds} rounds.")
        return 1
    print("Last round, and growth from the middle third to the last:")
    for kind, mb in seen[-1].items():
        print(f"  {kind:16}{mb:6.0f} MB{verdict([r[kind] for r in seen])[0]:+8.1f}")
    grown, bad = verdict(memory)
    print(f"{grown:+} MB from the middle third to the last: {'it keeps growing' if bad else 'steady'} (limit {LIMIT} MB).")
    return bad


if __name__ == "__main__":
    sys.exit(main())
