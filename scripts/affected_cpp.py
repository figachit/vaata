#!/usr/bin/env python3
"""The .cpp files (src/, tests/) that include a changed header, directly or through other headers.

Usage: scripts/affected_cpp.py <changed header>...   (run from the repo root; prints one path a line)

Matches `#include "..."` by file name only, so it may name a file too many (two headers with one name), never too few.
clang-tidy and clazy use it to check what a header change can reach, instead of every file.
"""
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

INCLUDE = re.compile(r'^\s*#\s*include\s+"([^"]+)"', re.M)


def tracked():
    out = subprocess.run(["git", "ls-files", "src/*", "tests/*"], capture_output=True, text=True, check=True).stdout
    return [Path(p) for p in out.split() if p.endswith((".h", ".hpp", ".cpp")) and "third_party" not in p]


def affected(changed, files):
    includers = defaultdict(set)  # header file name -> files that include it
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
    print("\n".join(affected(sys.argv[1:], tracked())))
