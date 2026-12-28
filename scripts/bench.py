#!/usr/bin/env python3
"""Times the app's busiest moments on a library of 1000 titles. Close games and builds first.

    scripts/bench.py                        measures, and compares with this machine's baseline
    scripts/bench.py --save                 keeps the result as the baseline (build/bench-baseline.json)
    scripts/bench.py --env NAME=VALUE       with something set for the app
    scripts/bench.py path/to/vaata          default: build/release/vaata

The better of the runs counts: another program can only make the app slower. Ends with 1 when a moment got worse.
"""

import argparse
import json
import re
import sys

import testapp

BASELINE = testapp.ROOT / "build" / "bench-baseline.json"
RUNS = 2
# Two runs of one build differ by this much.
SLACK = {"missed": 5, "p99": 34, "worst": 50, "memory": 25}
UNITS = {"missed": "", "p99": " ms", "worst": " ms", "memory": " MB"}

# (name, steps before, steps measured)
MOMENTS = [
    ("home row", "wait 4000", "hold Right 2500; wait 2700"),
    ("home to grid", "wait 300", "key Down; wait 500; key Down; wait 500"),
    ("grid scroll", "wait 300", "hold Down 4000; wait 4300"),
    ("open and close a title", "wait 300", "; ".join(["key Return; wait 900; key Escape; wait 700"] * 3)),
    ("change tab", "wait 300", "; ".join(["key PageDown; wait 600"] * 3 + ["key PageUp; wait 600"] * 3)),
    ("change section", "key Escape; wait 700", "; ".join(["key F3; wait 500; key Down; key Return; wait 1200",
                                                          "key F3; wait 500; key Up; key Return; wait 1200"])),
    ("search", "key /; wait 800", "real n; wait 500; real i; wait 500; real g; wait 500"),
    ("settings", "key Escape; wait 700", "key F3; wait 500; key Down; key Down; key Down; key Return; wait 900; key Escape; wait 700"),
]


def measure(app):
    steps = "; ".join(f"{before}; measure; {during}; measured {name}" for name, before, during in MOMENTS)
    log = app.run(steps + "; quit")
    return {r["label"]: r for r in map(json.loads, re.findall(r"bench (\{.*\})", log))}


def best(runs):
    return {name: {key: min(run[name][key] for run in runs) for key in SLACK} for name, _, _ in MOMENTS}


def regressions(now, before):
    return [f"{name}: {key} went from {before[name][key]} to {now[name][key]}{UNITS[key]}"
            for name in now if name in before for key, slack in SLACK.items() if now[name][key] > before[name][key] + slack]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("binary", nargs="?", default=testapp.ROOT / "build/release/vaata")
    parser.add_argument("--save", action="store_true")
    parser.add_argument("--env", action="append", default=[], metavar="NAME=VALUE")
    args = parser.parse_args()

    env = dict(e.split("=", 1) for e in args.env)
    app = testapp.App(args.binary, testapp.library(940, 60), {"ui/display": "close"}, profile="bench", env=env)
    if not (app.home / "data").exists():
        app.run("wait 20000; quit")  # fills the library, so the runs start as at home
    runs = [measure(app) for _ in range(RUNS)]
    if any(len(run) < len(MOMENTS) for run in runs):
        print(f"The app stopped early, see {app.home / 'app.log'}")
        return 1
    now = best(runs)
    print(f"{'':24}{'missed':>8}{'p99 ms':>8}{'worst ms':>10}{'memory MB':>11}")
    for name, r in now.items():
        print(f"{name:24}{r['missed']:>8}{r['p99']:>8}{r['worst']:>10}{r['memory']:>11}")
    if args.save:
        BASELINE.parent.mkdir(exist_ok=True)
        BASELINE.write_text(json.dumps(now, indent=1) + "\n")
        print(f"Saved as the baseline: {BASELINE}")
    elif BASELINE.exists():
        worse = regressions(now, json.loads(BASELINE.read_text()))
        print("\n".join(["Worse than the baseline:", *worse]) if worse else "No worse than the baseline.")
        return bool(worse)
    return 0


if __name__ == "__main__":
    sys.exit(main())
