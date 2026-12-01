# Project instructions

Controller-first movie and TV library for the Steam Deck (Gaming Mode), built as a per-user Flatpak.
Qt 6.11 (KDE runtime) with Qt Quick, libmpv for playback, FFmpeg, SQLite, TMDB and OpenSubtitles.

## Layout

- `src/core`: scanner, filename parser, NFO, TMDB client, image cache, SQLite library (`Library` is the `library`
  context property), settings (`AppSettings` = `settings`). Built as `kinazala_core`, shared with the tests.
- `src/player`: `MpvItem` (libmpv Qt Quick item, `QML_ELEMENT`), trailer resolver (yt-dlp).
- `src/input`: SDL3 gamepad, HDMI-CEC, key injection. `src/subs`: OpenSubtitles.
- `qml/`: the UI. `Theme.qml` is a singleton (colors, sizes, fonts, `Theme.px()`).
- `tests/`: Qt Test (`tst_*.cpp`), registered in `CMakeLists.txt`.

## Build and test

- Flatpak: `./build.sh install` builds and installs on the device; `./build.sh` writes the single-file
  installer `kinazala.flatpak`. Developer loop inside the SDK (after a one-time
  `flatpak run org.flatpak.Builder --user --stop-at=kinazala --state-dir=$HOME/.cache/kinazala-fb build-dir org.kinazala.Kinazala.yml`; if the project is on another drive than `$HOME`, use
  `--state-dir=$PWD/.flatpak-builder`, as `build.sh` does; on NTFS, exFAT or FAT, put `build-dir` and the state dir under
  `$HOME/.cache` instead):
  `flatpak build --filesystem=$PWD build-dir sh -c "cd $PWD && PKG_CONFIG_PATH=/app/lib/pkgconfig cmake --preset dev && cmake --build --preset dev && ctest --preset dev"`.
- Plain CMake (needs Qt 6.5+ with Qt Multimedia, libmpv, FFmpeg dev packages) with the presets in `CMakePresets.json`:
  `cmake --preset dev && cmake --build --preset dev && ctest --preset dev` (builds in `build/dev`).
  Other presets: `ci` (-Werror, sanitizers, coverage, no QML cache), `asan` (ASan+UBSan), `tsan`, `coverage`, `profile` (perf/hotspot/heaptrack),
  `release`. ccache and mold are used when installed.
- App test script: `kinazala --windowed --script "wait 2000; key Down; key Return; shot /tmp/a.png; quit"`.

## Adding a dependency

A new Qt module (`find_package(Qt6 ... COMPONENTS ...)`) or library (`pkg_check_modules`) goes in all of these, in
the same commit:
- `CMakeLists.txt`: the component and the `target_link_libraries` of the targets that use it.
- `.github/actions/setup/action.yml` (the setup every CI job uses): a Qt module in `modules:` (aqt name: `qt` +
  the component in lower case, e.g. Multimedia -> `qtmultimedia`); a library's `-dev` package in `apt-get install`.
- `org.kinazala.Kinazala.yml`: nothing for Qt modules in the KDE runtime; anything else is a new module there.
- This file, Build and test: the packages a plain CMake build needs.

`scripts/check.sh deps` checks the first two (no build needed). It runs in CI first and in the pre-push hook;
run it yourself after touching `CMakeLists.txt`.

## Before pushing

Never push to `main` or `next`: push a branch and open a pull request, so CI runs before the change lands (every check
must pass, and one failing step hides the ones after it). Open it against `next`: `main` is released code and only takes
a release (`next` into `main`) or a hotfix. See `CONTRIBUTING.md`. Before pushing, build with the `ci` preset and run
`BUILD=build/ci scripts/check.sh` (deps, format, tidy, clazy, qml, test) on that build, and fix everything it reports, also
findings in code you didn't touch. If a tool is missing (clazy, clang-format 23.1.5), install it rather than skip
the check.

## CI minutes

The repository is private, so GitHub bills every job minute (2000 a month on the free plan). Keep CI cheap: one run and
one build per push, only the docs standard for docs-only changes (the Scope step in `checks.yml`), ccache in the setup action, clang-tidy and clazy
(and their install) only when C++ or the build changed, and only on the changed files of a pull request (`TIDY_BASE`,
see `scripts/check.sh`). No scheduled runs. Caches made on a branch are seen only by it and by `main`: run Checks by
hand on `main` now and then to make new branches start warm. Open a pull request as a draft (`gh pr create --draft`) while it is not ready: a draft is not checked, and marking it
ready runs CI. Batch small changes into one pull request and push once, not after
each edit (an older run of the same pull request is cancelled, but it was already billed from its start). A new job or
workflow must use `./.github/actions/setup` (`scripts/check.sh deps` checks it) and set `timeout-minutes`.

## Code checks

Run `scripts/check.sh` (all) or `deps` / `docs` / `format` / `fix` / `tidy` / `clazy` / `qml` / `test` / `coverage` before committing
(`build/dev` by default, `BUILD=` for another). CI (`checks.yml`) runs the same on pull requests, in one job and one
build (the `ci` preset: Debug, -Werror, ASan + UBSan, coverage, no QML cache, so the tests run under the sanitizers too), and every
check must pass. `main` is not checked again after a merge. The coverage number is in the summary of each Checks run
(never a gate); the HTML report (`coverage.yml`) only runs when started by hand. A local `ci`
build inside the Flatpak SDK reports leaks in the KDE platform theme plugin (`tst_input`); that is the sandbox, not CI.
- Warnings: `-Wall -Wextra` on our targets, errors in CI (`ci` preset). Fix them rather than silencing.
- clazy: Qt checks, `level0,level1` without `qstring-ref` (it suggests Qt 5 API).
- Sanitizers: `tsan` is local only (Qt isn't built with TSan, so CI would see false alarms inside Qt). A TSan
  false alarm from an uninstrumented library goes in `tests/sanitizers/tsan.supp` with a reason.
- C++ formatting: `.clang-format` (WebKit-based, 130 columns), with clang-format 23.1.5 exactly (other
  versions format differently). All developer tools, pinned: `pip install --user -r requirements-dev.txt`.
- Git hooks: `lefthook.yml`. Once per clone: `pip install --user -r requirements-dev.txt && lefthook install`.
  Commits then format their C++ files automatically, and a push with unformatted code or a dependency CI
  doesn't install is refused.
- Docs standard: `acceptance/test-repo-standard.mjs` (config `.repo-standard.json`) holds README, CHANGELOG, CONVENTIONS,
  CONTRIBUTING and LICENSE to a fixed shape; `scripts/check.sh docs` runs it (needs Node). A user-facing change adds a
  CHANGELOG entry under `[Unreleased]`. Never hand-edit the lint; the plugin that installed it regenerates it.
- Claude Code: `.claude/settings.json` formats each C++ file Claude edits right after the edit
  (`scripts/claude-format-hook.sh`, clang-format 23.1.5; without it, a note says the file wasn't formatted).
- clang-tidy: `.clang-tidy` (bugprone, analyzer, performance). Needs `compile_commands.json` (on by default).
- qmllint: `.qmllint.ini`; runs the `all_qmllint` build target, and any warning fails. Unqualified access is
  off because the C++ objects are context properties. For a lookup that is dynamic on purpose, end the line
  with `// qmllint disable <category>`; for a clang-tidy false alarm, `// NOLINT(<check>): reason`.
- No qmlformat: it can't keep the compact QML style below.

## Reviews with the Qt skills

Use Qt's review skills from https://github.com/TheQtCompanyRnD/agent-skills (install the plugin, or clone the
repo and follow each skill's `SKILL.md`):
- `qt-cpp-review` for C++ (`skills/qt-cpp-review`): its linter
  `references/lint-scripts/qt_review_lint.py --summary`, then the A1-A6 deep analysis. Framework mode off.
- `qt-qml-review` for QML (`skills/qt-qml-review`): `references/lint-scripts/qt_qml_lint.py --summary
  --qmllint=<Qt 6.11>/bin`, then the A1-A7 deep analysis.

Run them on the diff before committing larger changes, and on the whole tree now and then. Both are read-only:
check each finding against the code before fixing it (both report false alarms), and skip pure style rules
(`QPair`/`qMin`, `var`, property order, `font {}` grouping) unless a style pass is planned.

## Conventions

- QML style: compact one-line objects are fine (`Timer { id: t; interval: 500; onTriggered: ... }`); ids
  qualify outer lookups (`page.x`, not bare `x`); guard `isAutoRepeat` on A/Return actions; handle both
  `Keys.onReturnPressed` and `Keys.onEnterPressed`.
- Database schema: add a new `step(N, {...})` in `Database::migrate()`; never change an old step.
- Watch state must survive rescans, moves and unplugged drives (`missing=1` hides, never deletes).
- User-facing text goes through `tr()` / `qsTr()`; keep it short and plain.
- Comments explain why, in plain sentences.
- Deliberate choices: when the user makes a specific call about how the app looks, behaves or reads (picks one
  option, overrules a recommendation, rejects a proposal, or states a preference), add one or two lines to
  "Deliberate choices" in `DESIGN.md` in the same commit: what was chosen, and why if they said. When a later call
  replaces one, edit its line. Don't record routine instructions or bug reports.
- Whole pixels: any size, offset or space in the UI is a whole (even) pixel at every screen and text size. See
  `DESIGN.md`, Whole pixels.
- Asked for design variants or options: make a preview page (an artifact) with the options, each in its real states
  and with a short note, so they can be compared and chosen. Don't only describe them in text.
