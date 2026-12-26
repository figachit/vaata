#!/usr/bin/env bash
# On the ci build, as scripts/lint.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
export BUILD=${BUILD:-build/ci}
[ -f "$BUILD/CMakeCache.txt" ] || cmake --preset ci -DVAATA_REQUIRE_SDL3=ON
cmake --build "$BUILD"
scripts/check.sh test
