#!/bin/sh
# Code checks, the same ones CI runs.
#
#   scripts/check.sh          all checks
#   scripts/check.sh format   C++ formatting (clang-format)
#   scripts/check.sh fix      apply C++ formatting (all files, or the ones given)
#   scripts/check.sh tidy     clang-tidy (bugs, performance)
#   scripts/check.sh clazy    clazy (Qt-specific checks)
#   scripts/check.sh qml      qmllint (Qt 6.5+ build)
#   scripts/check.sh test     unit tests
#   scripts/check.sh coverage tests with a coverage report (coverage preset, gcovr)
#
# tidy, clazy, qml and test need a CMake build: build/dev by default (the
# dev preset), or BUILD=<dir>. Set one up once with
#   cmake --preset dev && cmake --build --preset dev
set -e
cd "$(dirname "$0")/.."
BUILD=${BUILD:-build/dev}
what=${1:-all}

cpp_files() { git ls-files 'src/*.cpp' 'src/*.h' 'tests/*.cpp'; }

# The same clang-format as CI, so formatting doesn't depend on the machine.
CLANG_FORMAT_VERSION=18.1.8
need_clang_format() {
    if ! command -v clang-format >/dev/null 2>&1 \
        || ! clang-format --version | grep -q " $CLANG_FORMAT_VERSION"; then
        echo "Needs clang-format $CLANG_FORMAT_VERSION: pip install --user clang-format==$CLANG_FORMAT_VERSION" >&2
        exit 2
    fi
}

need_build() {
    if [ ! -f "$BUILD/CMakeCache.txt" ]; then
        echo "No build in $BUILD/. Configure one first (see the top of this script) or set BUILD=." >&2
        exit 2
    fi
}

format() {
    need_clang_format
    echo "== clang-format"
    cpp_files | xargs clang-format --dry-run -Werror
}

fix() {
    need_clang_format
    echo "== clang-format (applying)"
    if [ $# -gt 0 ]; then
        clang-format -i "$@"
    else
        cpp_files | xargs clang-format -i
    fi
}

tidy() {
    need_build
    echo "== clang-tidy"
    [ -f "$BUILD/compile_commands.json" ] || { echo "Reconfigure $BUILD with -DCMAKE_EXPORT_COMPILE_COMMANDS=ON" >&2; exit 2; }
    out=$(git ls-files 'src/*.cpp' | xargs -n 1 clang-tidy -p "$BUILD" --quiet 2>/dev/null || true)
    echo "$out"
    if echo "$out" | grep -q "warning:"; then
        echo "clang-tidy: $(echo "$out" | grep -c "warning:") warning(s)" >&2
        return 1
    fi
}

clazy_() {
    need_build
    command -v clazy-standalone >/dev/null 2>&1 || { echo "Needs clazy (e.g. apt install clazy)" >&2; exit 2; }
    echo "== clazy ($(clazy-standalone --version | head -n 1))"
    # CLAZY_ARGS: extra options, e.g. older C++ headers (see checks.yml) when
    # clazy's clang is older than the system's.
    # level0+1: Qt mistakes with few false alarms. qstring-ref suggests
    # leftRef() and friends, which Qt 6 removed.
    out=$(git ls-files 'src/*.cpp' | xargs -n 1 clazy-standalone -p "$BUILD" $CLAZY_ARGS \
        -checks=level0,level1,no-qstring-ref --ignore-dirs='(/usr/|/Qt/|/build/)' 2>&1 || true)
    printf '%s\n' "$out" | grep -E "warning:|error:" | head -n 100 || true
    if echo "$out" | grep -qE "warning:|error:"; then
        echo "clazy: $(echo "$out" | grep -cE "warning:|error:") finding(s)" >&2
        return 1
    fi
}

coverage() {
    BUILD=build/coverage
    need_build
    command -v gcovr >/dev/null 2>&1 || { echo "Needs gcovr: pip install --user gcovr" >&2; exit 2; }
    echo "== coverage"
    find "$BUILD" -name '*.gcda' -delete
    ctest --preset coverage
    gcovr --root . --filter 'src/' --exclude-unreachable-branches --print-summary \
        --txt "$BUILD/coverage.txt" --html-details "$BUILD/coverage.html" "$BUILD"
    echo "Report: $BUILD/coverage.html (summary in $BUILD/coverage.txt)"
}

qml() {
    need_build
    echo "== qmllint"
    # The build target succeeds even with warnings: count them ourselves.
    out=$(cmake --build "$BUILD" --target all_qmllint 2>&1) || { echo "$out"; return 1; }
    echo "$out"
    if echo "$out" | grep -q "^Warning:"; then
        echo "qmllint: $(echo "$out" | grep -c "^Warning:") warning(s)" >&2
        return 1
    fi
}

test_() {
    need_build
    echo "== tests"
    QT_QPA_PLATFORM=${QT_QPA_PLATFORM:-offscreen} ctest --test-dir "$BUILD" --output-on-failure
}

case "$what" in
    format) format ;;
    fix) shift; fix "$@" ;;
    tidy) tidy ;;
    clazy) clazy_ ;;
    qml) qml ;;
    test) test_ ;;
    coverage) coverage ;;
    all)
        status=0
        format || status=1
        tidy || status=1
        clazy_ || status=1
        qml || status=1
        test_ || status=1
        exit $status ;;
    *) sed -n '2,16p' "$0"; exit 2 ;;
esac
