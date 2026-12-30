#!/usr/bin/env python3
"""Usage: scripts/affected_cpp.py <changed header>...

The .cpp files that include a changed header, directly or not. By file name only: maybe one too many, never too few.
"""
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

INCLUDE = re.compile(r'^\s*#\s*include\s+"([^"]+)"', re.M)


def sources():
    out = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", "src/*", "tests/*"],
                         capture_output=True, text=True, check=True).stdout
    return [Path(p) for p in out.split() if p.endswith((".h", ".hpp", ".cpp")) and "third_party" not in p]


def affected(changed, files):
    includers = defaultdict(set)
    for f in files:
        for inc in INCLUDE.findall(f.read_text(encoding="utf-8", errors="replace")):
            includers[Path(inc).name].add(f)
    seen, queue = set(), [Path(c).name for c in changed]
    while queue:
        for f in includers.get(queue.pop(), ()):
            if f not in seen:
                seen.add(f)
                if f.suffix in (".h", ".hpp"):
                    queue.append(f.name)
    return sorted(str(f) for f in seen if f.suffix == ".cpp")


if __name__ == "__main__":
    print("\n".join(affected(sys.argv[1:], sources())))
