#!/usr/bin/env python3
"""Walks the real screens and lists text that is cut, squeezed or drawn over other text (src/LayoutAudit.h),
and every warning the app logs on the way.

    scripts/layout-audit.py [path/to/vaata]     default: build/dev/vaata

Every screen at every interface size, on the Deck's screen and a TV, in a window nobody sees (scripts/testapp.py). Ends
with 1 when it finds something. Pictures of each screen are kept in the folder it prints.
"""

import re
import sys
from concurrent.futures import ThreadPoolExecutor

import testapp

# (name, distance, text size, window)
SETUPS = [("deck-default", "close", "default", (1280, 800)), ("deck-largest", "close", "largest", (1280, 800)),
          ("deck-smaller", "close", "smaller", (1280, 800)), ("tv-default", "couch", "default", (1920, 1080)),
          ("tv-largest", "couch", "largest", (1920, 1080))]
# Desktop services that the hidden session doesn't have.
NOT_OURS = ("host portal", "Screen saver inhibit failed")
SECTIONS = 9


def walk(shots):
    """The script steps: go to a screen, let it settle, look."""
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
    go("Escape", "F1")
    look("sort-and-filter")
    go("Escape", "Right", "Return")
    look("show")
    go("Escape", "Left", "Return")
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
    go("Escape", "Escape", "F3")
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
        # Everything the app warned of: the audit's own finds, and a binding or a picture that fails on some screen.
        warned = [w.removeprefix("audit ") for w in re.findall(r"^\S+ [WCE] (.*)", log, re.M)]
        found = [w for w in warned if not any(expected in w for expected in NOT_OURS)]
        # The keys no longer lead where the walk thinks: two screens are the same picture, or it ended early.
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
