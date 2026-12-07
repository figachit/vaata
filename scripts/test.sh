#!/usr/bin/env bash
# The unit tests and the repo tests, on the ci build (configured and built when needed, as in scripts/lint.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
export BUILD=${BUILD:-build/ci}
[ -f "$BUILD/CMakeCache.txt" ] || cmake --preset ci -DKINAZALA_REQUIRE_SDL3=ON
cmake --build "$BUILD"
scripts/check.sh test
