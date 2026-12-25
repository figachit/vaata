#!/usr/bin/env python3
"""Remembers which C++ files clang-tidy and clazy found clean, so a push that did not change them skips them.
(tidy-lite is clang-tidy without its static analyzer: a file clean under it is not known clean under tidy.)

  scripts/lint_cache.py todo   <tool> <build dir> <file>...   the files not known clean (one a line)
  scripts/lint_cache.py record <tool> <build dir> <file>...   remember these files as clean

A file's key is a hash of: the tool and its settings (version, .clang-tidy, CLAZY_ARGS, the Qt in use), the file's compile
command, its contents, and the contents of every repo header it includes, directly or not (matched by file name, so it
may include a header too many, never too few). Qt, the standard library and the compiler are fixed by the CI image; the
image changing means a new Qt path or tool version, hence new keys. The markers live in <build dir>/lint-cache (CI keeps
that folder in actions/cache; locally it sits in the build folder).
"""
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

INCLUDE = re.compile(r'^\s*#\s*include\s+"([^"]+)"', re.M)
VERSION_CMD = {"tidy": ["clang-tidy", "--version"], "tidy-lite": ["clang-tidy", "--version"], "clazy": ["clazy-standalone", "--version"]}


def read(p):
    return Path(p).read_bytes()


def repo_sources():
    out = subprocess.run(["git", "ls-files", "src/*", "tests/*"], capture_output=True, text=True, check=True).stdout
    by_name = {}
    for p in out.split():
        if p.endswith((".h", ".hpp")) and "third_party" not in p:
            by_name.setdefault(Path(p).name, []).append(p)
    return by_name


def closure(file, by_name):
    seen, queue = set(), [file]
    while queue:
        f = queue.pop()
        for inc in INCLUDE.findall(read(f).decode("utf-8", "replace")):
            for h in by_name.get(Path(inc).name, ()):
                if h not in seen:
                    seen.add(h)
                    queue.append(h)
    return sorted(seen)


def settings(tool):
    v = subprocess.run(VERSION_CMD[tool], capture_output=True, text=True).stdout
    extra = read(".clang-tidy").decode() if tool.startswith("tidy") else os.environ.get("CLAZY_ARGS", "")
    return "\n".join([tool, v, extra, os.environ.get("QT_ROOT_DIR", "")])


def keys(tool, build, files):
    commands = {os.path.relpath(c["file"], "."): c.get("command") or " ".join(c["arguments"])
                for c in json.loads(read(Path(build) / "compile_commands.json"))}
    by_name, base = repo_sources(), settings(tool)
    out = {}
    for f in files:
        h = hashlib.sha256(base.encode())
        h.update(commands.get(f, "").encode())
        for p in [f] + closure(f, by_name):
            h.update(p.encode())
            h.update(read(p))
        out[f] = f"{tool}-{h.hexdigest()}"
    return out


def main(mode, tool, build, files):
    cache = Path(build) / "lint-cache"
    k = keys(tool, build, files)
    if mode == "todo":
        print("\n".join(f for f in files if not (cache / k[f]).exists()))
    else:
        cache.mkdir(parents=True, exist_ok=True)
        for f in files:
            (cache / k[f]).touch()


if __name__ == "__main__":
    if len(sys.argv) < 4 or sys.argv[1] not in ("todo", "record") or sys.argv[2] not in VERSION_CMD:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:])
