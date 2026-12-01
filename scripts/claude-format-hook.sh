#!/bin/sh
# Claude Code PostToolUse hook (.claude/settings.json): formats a C++ file of
# this repo right after Claude edits or writes it, with the clang-format
# version CI uses. Never blocks the edit.
f=$(python3 -c 'import json, sys; print((json.load(sys.stdin).get("tool_input") or {}).get("file_path", ""))' 2>/dev/null)
case "$f" in
    *.cpp | *.h) ;;
    *) exit 0 ;;
esac
root=${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
case "$f" in
    "$root"/*) ;;
    *) exit 0 ;; # not ours: another project's style
esac
[ -f "$f" ] || exit 0
if ! clang-format --version 2>/dev/null | grep -q " 23\.1\.5"; then
    echo '{"systemMessage": "C++ not formatted: needs clang-format 23.1.5 (see README.md, Set up a development machine)"}'
    exit 0
fi
clang-format -i "$f"
