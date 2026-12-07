#!/usr/bin/env bash
# Every check but the tests, on the ci build (Debug, -Werror, sanitizers): configures and builds it when needed.
# The boilerplate's entry point; scripts/check.sh has the single checks.
set -euo pipefail
cd "$(dirname "$0")/.."
export BUILD=${BUILD:-build/ci}
[ -f "$BUILD/CMakeCache.txt" ] || cmake --preset ci -DKINAZALA_REQUIRE_SDL3=ON
cmake --build "$BUILD"
status=0
for check in deps format tidy clazy qml; do scripts/check.sh "$check" || status=1; done
exit "$status"
