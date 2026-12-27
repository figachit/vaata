#!/usr/bin/env python3
"""Lists text that is cut, squeezed or drawn over other text on the real screens, and the warnings the app logs.

    scripts/layout-audit.py [path/to/vaata]     default: build/dev/vaata

Ends with 1 when it finds something. Pictures of each screen are kept in the folder it prints.
"""

import re
import sys
from concurrent.futures import ThreadPoolExecutor

import testapp

# (name, distance, text size, window)
SETUPS = [("deck-default", "close", "default", (1280, 800)), ("deck-largest", "close", "largest", (1280, 800)),
          ("deck-smaller", "close", "smaller", (1280, 800)), ("tv-default", "couch", "default", (1920, 1080)),
          ("tv-largest", "couch", "largest", (1920, 1080)),
          ("4k-largest", "couch", "largest", (3840, 2160))]
# The hidden session doesn't have these services.
NOT_OURS = ("host portal", "Screen saver inhibit failed")
SECTIONS = 9


def walk(shots):
    steps = ["wait 5000"]

    def look(name):
        steps.extend(["wait 900", f"shot {shots}/{name}.png", f"audit {name}"])

    def go(*keys):
        steps.extend(f"key {k}; wait 350" for k in keys)

    look("home")
    go("Down", "Down")
    look("grid")
    go("F10")
    look("title-menu")
    go("Escape", "F2")
    look("sort")
    go("Escape", "PageDown", "F2")
    look("edit-tab")
    go("Up", "Return")
    look("tab-name")
    go("Escape", "Escape", "Up", "Right", "Right", "Return")
    look("add-tab")
    go("Escape", "PageUp", "PageUp", "Down", "Down", "Return")
    look("title")
    go("Return")
    steps.append("wait 2500")
    go("Up")
    look("player")
    go("Escape", "F2")
    look("audio-panel")
    go("Escape", "F1")
    look("subtitle-panel")
    go("Escape", "Escape")
    steps.append("wait 800")
    go("Escape", "/")
    look("search")
    steps.append("real a")
    look("search-results")
    go("Escape", "Escape")
    steps.append("wait 800")
    go("F3")
    look("menu")
    go("Down", "Return")
    look("series")
    go("Return")
    look("show")
    go("Escape", "F3", "Down", "Down", "Return")
    for i in range(SECTIONS):
        if i:
            go("PageDown")
        look(f"settings-{i}")
    return "; ".join(steps + ["quit"])


def main():
    binary = sys.argv[1] if len(sys.argv) > 1 else testapp.ROOT / "build/dev/vaata"
    folder = testapp.library(40, 6)

    def check(setup):
        name, distance, text, size = setup
        app = testapp.App(binary, folder, {"ui/display": distance, "ui/textSize": text}, profile=name)
        shots = app.home / "shots"
        shots.mkdir(parents=True, exist_ok=True)
        script = walk(shots)
        log = app.run(script, size)
        looked = re.findall(r"audit (\S+): \d+ found", log)
        warned = [w.removeprefix("audit ") for w in re.findall(r"^\S+ [WCE] (.*)", log, re.M)]
        found = [w for w in warned if not any(expected in w for expected in NOT_OURS)]
        # The keys no longer lead where the walk thinks.
        seen = {}
        for screen in looked:
            other = seen.setdefault((shots / f"{screen}.png").read_bytes(), screen)
            if other != screen:
                found.append(f"{screen}: not reached, it is still {other}")
        if len(looked) != script.count("audit "):
            found.append(f"stopped after {len(looked)} screens")
        return name, shots, len(looked), found

    with ThreadPoolExecutor(len(SETUPS)) as pool:
        results = list(pool.map(check, SETUPS))
    bad = False
    for name, shots, looked, found in results:
        print(f"{name}: {looked} screens, {len(found)} problems ({shots})")
        for line in found:
            print("  " + line)
        bad |= bool(found)
    return bad


if __name__ == "__main__":
    sys.exit(main())
