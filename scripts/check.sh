#!/bin/sh
# Code checks, the same ones CI runs.
#
#   scripts/check.sh          all checks
#   scripts/check.sh format   C++ formatting (clang-format)
#   scripts/check.sh fix      apply C++ formatting (all files, or the ones given)
#   scripts/check.sh tidy     clang-tidy (bugs, performance)
#   scripts/check.sh qml      qmllint (Qt 6.5+ build)
#   scripts/check.sh test     unit tests
#
# tidy, qml and test need a CMake build directory: build/ by default,
# or BUILD=<dir>. Configure it once with
#   cmake -S . -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON && cmake --build build
set -e
cd "$(dirname "$0")/.."
BUILD=${BUILD:-build}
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
    qml) qml ;;
    test) test_ ;;
    all)
        status=0
        format || status=1
        tidy || status=1
        qml || status=1
        test_ || status=1
        exit $status ;;
    *) sed -n '2,13p' "$0"; exit 2 ;;
esac
