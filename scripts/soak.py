#!/usr/bin/env python3
"""Uses the app for a long time and checks that its memory stops growing. Local only, run by hand: CI never does.

    scripts/soak.py                     20 minutes
    scripts/soak.py --minutes 120       longer finds slower leaks
    scripts/soak.py path/to/vaata       default: build/release/vaata

The same round again and again: scroll Home and the grid, change tabs, open a title and a show, play a video, search, open
Settings, go back Home. The memory is read at the end of each round, at the same place, so what grows is what a round left
behind. The first third fills the caches and isn't judged. After it, the memory of the last third must be within LIMIT of
the middle third. Every reading is kept in the file it prints. In a window nobody sees (scripts/testapp.py).
"""

import argparse
import json
import re
import statistics
import sys

import testapp

LIMIT = 15  # MB between the middle third and the last one: more than rounds differ by on their own
ROUND_SECONDS = 44
ROUND = ("hold Right 1500; wait 1700; key Down; wait 500; key Down; wait 500; hold Down 3000; wait 3300; "
         + "key PageDown; wait 700; " * 3 + "key PageUp; wait 700; " * 3
         + "key Return; wait 1200; key Return; wait 5000; key F2; wait 600; key Escape; wait 400; key Escape; wait 1200; "
         "key Escape; wait 900; key Right; wait 300; key Return; wait 1200; key Escape; wait 900; "
         "key /; wait 900; real n; wait 600; real i; wait 600; key Escape; wait 500; key Escape; wait 700; "
         "key F3; wait 900; " + "key PageDown; wait 300; " * 7 + "key Escape; wait 900; "
         "key Escape; wait 700; key Escape; wait 1500; measure; wait 500; measured round")


def verdict(memory):
    """(MB grown from the middle third to the last, whether that is too much)."""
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
    log = app.run(f"wait 4000; loop; {ROUND}; repeat {rounds}; quit", timeout=rounds * ROUND_SECONDS * 2 + 60)
    memory = [json.loads(r)["memory"] for r in re.findall(r"bench (\{.*\})", log)]
    out = app.home / "soak.json"
    out.write_text(json.dumps(memory))
    print(f"MB after each round: {' '.join(f'{m:.0f}' for m in memory)}\nKept in {out}")
    if len(memory) < rounds:
        print(f"The app stopped after {len(memory)} of {rounds} rounds.")
        return 1
    grown, bad = verdict(memory)
    print(f"{grown:+} MB from the middle third to the last: {'it keeps growing' if bad else 'steady'} (limit {LIMIT} MB).")
    return bad


if __name__ == "__main__":
    sys.exit(main())
