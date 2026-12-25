#!/bin/sh
# Code checks, the same ones CI runs.
#
#   scripts/check.sh          all checks
#   scripts/check.sh deps     CI installs every dependency CMakeLists.txt needs
#   scripts/check.sh format   C++ formatting (clang-format)
#   scripts/check.sh fix      apply C++ formatting (all files, or the ones given)
#   scripts/check.sh tidy     clang-tidy (bugs, performance)
#   scripts/check.sh clazy    clazy (Qt-specific checks)
#   scripts/check.sh qml      qmllint (Qt 6.5+ build)
#   scripts/check.sh test     unit tests, and the repo tests (scripts/check.sh repo)
#   scripts/check.sh repo     the repo tests: workflows, release config, scripts (Python; Node for the release config)
#   scripts/check.sh coverage tests with a coverage report (coverage preset, gcovr)
#   scripts/check.sh report   the coverage report of the last test run (a build with VAATA_COVERAGE, e.g. ci)
#
# TIDY_BASE=<git ref> limits tidy and clazy to the .cpp files changed since that ref (CI uses the pull request's base), and
# tidy's static analyzer to the files the change touched.
#
# tidy, clazy, qml and test need a CMake build: build/dev by default (the
# dev preset), or BUILD=<dir>; coverage uses build/coverage by default. Set
# one up once with
#   cmake --preset dev && cmake --build --preset dev
# Tools: see README.md, Set up a development machine
set -e
cd "$(dirname "$0")/.."
BUILD_GIVEN=${BUILD:-}
BUILD=${BUILD:-build/dev}
what=${1:-all}

# Without git (a worktree in a container that doesn't see the main checkout) every file list is empty, and an empty list passes.
git rev-parse --git-dir >/dev/null || { echo "check.sh: git can't read this checkout, so there is nothing to list" >&2; exit 2; }

cpp_files() { git ls-files 'src/*.cpp' 'src/*.h' 'tests/*.cpp' ':!src/third_party'; }

# The same clang-format as CI, so formatting doesn't depend on the machine.
CLANG_FORMAT_VERSION=23.1.5
need_clang_format() {
    if ! command -v clang-format >/dev/null 2>&1 \
        || ! clang-format --version | grep -q " $CLANG_FORMAT_VERSION"; then
        echo "Needs clang-format $CLANG_FORMAT_VERSION (see README.md, Set up a development machine)" >&2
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

# The files to tidy: all of them, or with TIDY_BASE=<git ref> (a pull request's base, in CI) only what the change can
# reach: the .cpp files changed since it, and the .cpp files that include a changed header (scripts/affected_cpp.py).
# A changed build file or .clang-tidy can affect any file, so those mean all of them.
tidy_files() {
    all=$(git ls-files 'src/*.cpp' 'tests/*.cpp' ':!src/third_party')
    [ -n "$TIDY_BASE" ] || { echo "$all"; return; }
    changed=$(git diff --name-only --diff-filter=d "$TIDY_BASE"...HEAD 2>/dev/null) || { echo "$all"; return; }
    if echo "$changed" | grep -qE '(^|/)CMakeLists\.txt$|^CMakePresets\.json$|^\.clang-tidy$'; then
        echo "$all"
    else
        headers=$(echo "$changed" | grep -E '^(src|tests)/.*\.(h|hpp)$' || true)
        {
            echo "$changed" | grep -E '^(src|tests)/.*\.cpp$' || true
            # shellcheck disable=SC2086
            [ -z "$headers" ] || python3 scripts/affected_cpp.py $headers
        } | sort -u | grep . || true
    fi
}

# Of the files given (on stdin), those not found clean by an earlier run of the same tool (scripts/lint_cache.py).
# LINT_CACHE=0 checks every file.
lint_todo() {
    if [ "${LINT_CACHE:-1}" = 0 ]; then cat; else xargs -r python3 scripts/lint_cache.py todo "$1" "$BUILD"; fi
}
# Remember these files (stdin) as clean.
lint_clean() {
    [ "${LINT_CACHE:-1}" = 0 ] || xargs -r python3 scripts/lint_cache.py record "$1" "$BUILD"
}

# clang-tidy on the files on stdin, one at a time and as many as cores. A file that passes is remembered as clean at once, not
# at the end: a run cut off (a timeout) keeps what it did. $1: the name it is remembered under; $2: checks added to
# .clang-tidy's (the command line's come last, so "-clang-analyzer-*" turns the analyzer off). Findings go to $3.
tidy_run() {
    TIDY_BUILD=$BUILD TIDY_TOOL=$1 TIDY_CHECKS=$2 TIDY_OUT=$3 TIDY_CACHE=${LINT_CACHE:-1} \
        xargs -r -n 1 -P "$(nproc)" sh -c '
        res=$(clang-tidy -p "$TIDY_BUILD" --quiet ${TIDY_CHECKS:+"-checks=$TIDY_CHECKS"} "$1" 2>/dev/null) \
            || res="$res
$1: error: clang-tidy failed (exit $?)"
        printf "%s\n" "$res" >> "$TIDY_OUT"
        printf "%s\n" "$res" | grep -qE "warning:|error:" || [ "$TIDY_CACHE" = 0 ] \
            || python3 scripts/lint_cache.py record "$TIDY_TOOL" "$TIDY_BUILD" "$1"' _
}

# The static analyzer (clang-analyzer-*) is about 40% of clang-tidy's time, more on the largest files. With TIDY_BASE it runs on the .cpp files
# the change touched; the files that only include a changed header get the other checks (a full run: no TIDY_BASE).
tidy() {
    need_build
    echo "== clang-tidy"
    [ -f "$BUILD/compile_commands.json" ] || { echo "Reconfigure $BUILD with -DCMAKE_EXPORT_COMPILE_COMMANDS=ON" >&2; exit 2; }
    files=$(tidy_files)
    own=
    if [ -n "$TIDY_BASE" ]; then
        own=$(git diff --name-only --diff-filter=d "$TIDY_BASE"...HEAD 2>/dev/null | grep -E '^(src|tests)/.*\.cpp$' || true)
    fi
    if [ -n "$own" ]; then
        full=$(echo "$files" | grep -xF "$own" || true)
        lite=$(echo "$files" | grep -vxF "$own" || true)
    elif [ -n "$TIDY_BASE" ]; then
        full=
        lite=$files
    else
        full=$files
        lite=
    fi
    todo_full=$(echo "$full" | grep . | lint_todo tidy || true)
    todo_lite=$(echo "$lite" | grep . | lint_todo tidy | lint_todo tidy-lite || true)
    [ -n "$todo_full$todo_lite" ] || { echo "no C++ file to check (none changed, or already found clean)"; return 0; }
    out=$(mktemp)
    # The largest first, so that a long one doesn't start last and run alone.
    [ -z "$todo_full" ] || todo_full=$(echo "$todo_full" | xargs ls -S)
    echo "$todo_full" | tidy_run tidy "" "$out"
    echo "$todo_lite" | tidy_run tidy-lite "-clang-analyzer-*" "$out"
    cat "$out"
    n=$(grep -cE "warning:|error:" "$out" || true)
    rm -f "$out"
    if [ "$n" -gt 0 ]; then
        echo "clang-tidy: $n finding(s)" >&2
        return 1
    fi
}

# A module or library missing from the CI image fails every job after the push. Checked here without a build: each Qt module must be in the image's `aqt install-qt ... -m`, each pkg-config library in its `apt-get install` line.
IMAGE=ci/Dockerfile
# deps_in <file> <modules line pattern>: what CMakeLists.txt needs, against the file that installs it.
deps_in() {
    local file=$1 modules apt c m p dev
    # Installed with every Qt (qtbase and qtdeclarative).
    local base=" Core Gui Widgets Sql Network Concurrent DBus OpenGL Test Xml PrintSupport Qml Quick QuickShapes QuickControls2 QuickLayouts QuickTest "
    modules=$(grep -E "$2" "$file")
    for c in $(sed -n 's/.*find_package(Qt6[^)]*COMPONENTS \([^)]*\)).*/\1/p' CMakeLists.txt); do
        case "$base" in *" $c "*) continue ;; esac
        # aqt's module name: Multimedia -> qtmultimedia, Svg -> qtsvg, ...
        m="qt$(echo "$c" | tr '[:upper:]' '[:lower:]')"
        if ! echo "$modules" | grep -qE "\b$m\b"; then
            echo "Qt$c: add '$m' to the Qt modules in $file" >&2
            status=1
        fi
    done
    # The apt-get line with its continuation lines joined.
    apt=$(awk '/\\$/ { sub(/\\$/, ""); printf "%s", $0; next } { print }' "$file" | grep "apt-get install")
    for p in $(sed -n 's/.*pkg_check_modules([A-Za-z0-9_]* REQUIRED IMPORTED_TARGET \([^)]*\)).*/\1/p' CMakeLists.txt); do
        case "$p" in lib*) dev="$p-dev" ;; *) dev="lib$p-dev" ;; esac
        if ! echo "$apt" | grep -qE "[[:space:]]$dev([[:space:]]|$)"; then
            echo "$p: add '$dev' to the apt-get install in $file" >&2
            status=1
        fi
    done
}
deps() {
    echo "== dependencies (CMakeLists.txt vs $IMAGE)"
    status=0
    deps_in "$IMAGE" "aqt install-qt"
    # Every job that builds runs in the CI image, so none can miss a tool. A job that needs no toolchain (a title check,
    # the release tool) says so on its line: `name:   # no toolchain`.
    for wf in .github/workflows/*.yml; do
        jobs=$(sed -n '/^jobs:/,$p' "$wf" | grep -cE "^  [a-z_-]+:$" || true)
        uses=$(grep -cE "^    container: ghcr.io/" "$wf" || true)
        if [ "$uses" -lt "$jobs" ]; then
            echo "Each job in $wf should run in the CI image: container: ghcr.io/... ($uses of $jobs do)" >&2
            status=1
        fi
    done
    [ $status -eq 0 ] && echo "ok"
    return $status
}

clazy_() {
    need_build
    command -v clazy-standalone >/dev/null 2>&1 || { echo "Needs clazy (e.g. apt install clazy)" >&2; exit 2; }
    echo "== clazy ($(clazy-standalone --version | head -n 1))"
    # CLAZY_ARGS: extra options, e.g. older C++ headers (see checks.yml) when
    # clazy's clang is older than the system's.
    # level0+1: Qt mistakes with few false alarms. qstring-ref suggests
    # leftRef() and friends, which Qt 6 removed.
    files=$(tidy_files | grep '^src/' | lint_todo clazy || true)
    [ -n "$files" ] || { echo "no C++ file to check (none changed, or already found clean)"; return 0; }
    out=$(echo "$files" | xargs -n 1 -P "$(nproc)" clazy-standalone -p "$BUILD" $CLAZY_ARGS \
        -checks=level0,level1,no-qstring-ref --ignore-dirs='(/usr/|/Qt/|/build/)' 2>&1 || true)
    printf '%s\n' "$out" | grep -E "warning:|error:" | head -n 100 || true
    if echo "$out" | grep -qE "warning:|error:"; then
        echo "clazy: $(echo "$out" | grep -cE "warning:|error:") finding(s)" >&2
        return 1
    fi
    echo "$files" | lint_clean clazy
}

coverage() {
    BUILD=${BUILD_GIVEN:-build/coverage}
    need_build
    echo "== coverage"
    find "$BUILD" -name '*.gcda' -delete
    QT_QPA_PLATFORM=${QT_QPA_PLATFORM:-offscreen} ctest --test-dir "$BUILD" --output-on-failure -j "$(nproc)"
    report
}

report() {
    need_build
    command -v gcovr >/dev/null 2>&1 || { echo "Needs gcovr (see README.md, Set up a development machine)" >&2; exit 2; }
    # The core only: the tests cover it, and the UI, player and input code
    # they can't reach would only dilute the number.
    gcovr --root . --filter 'src/core/' --exclude-unreachable-branches --print-summary \
        --txt "$BUILD/coverage.txt" --html-details "$BUILD/coverage.html" "$BUILD"
    echo "Report: $BUILD/coverage.html (summary in $BUILD/coverage.txt)"
}

repo() {
    echo "== repo tests"
    python3 -m unittest discover -s tests/repo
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
    QT_QPA_PLATFORM=${QT_QPA_PLATFORM:-offscreen} ctest --test-dir "$BUILD" --output-on-failure -j "$(nproc)"
    repo
}

case "$what" in
    deps) deps ;;
    format) format ;;
    fix) shift; fix "$@" ;;
    tidy) tidy ;;
    clazy) clazy_ ;;
    qml) qml ;;
    test) test_ ;;
    repo) repo ;;
    coverage) coverage ;;
    report) report ;;
    all)
        status=0
        deps || status=1
        format || status=1
        tidy || status=1
        clazy_ || status=1
        qml || status=1
        test_ || status=1
        exit $status ;;
    *) sed -n '2,20p' "$0"; exit 2 ;;
esac
