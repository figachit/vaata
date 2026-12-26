# AGENTS.md

Instructions for AI coding agents. These rules are mandatory. If a request
conflicts with them, stop and ask. Humans: see CONTRIBUTING.md.

## Project

Controller-first movie and TV library for the Steam Deck (Gaming Mode), built as a per-user Flatpak.
Qt 6.11 (KDE runtime) with Qt Quick, libmpv for playback, FFmpeg, SQLite, TMDB and OpenSubtitles.

- `src/core`: scanner, filename parser, NFO, TMDB client, image cache, SQLite library (`Library` is the `library`
  context property), settings (`AppSettings` = `settings`). Built as `vaata_core`, shared with the tests.
- `src/player`: `MpvItem` (libmpv Qt Quick item, `QML_ELEMENT`), trailer resolver (yt-dlp).
- `src/input`: SDL3 gamepad, HDMI-CEC, key injection. `src/subs`: OpenSubtitles.
- `qml/`: the UI. `Theme.qml` is a singleton (colors, sizes, fonts, `Theme.px()`).
- `tests/`: Qt Test (`tst_*.cpp`), registered in `CMakeLists.txt`. `tests/repo/`: Python tests of the workflows,
  the release config and the repo scripts.

## Priorities

Responsive first, then smooth, then light (`DESIGN.md`, Priorities, has the full rules). In practice:
- A press answers at once. Slow work gets an optimistic result, else a loading indicator; never a half-ready screen.
- Nothing slow on the UI thread: files, big queries, decoding and parsing go to a worker (as `src/core` already does
  with `QtConcurrent`) and come back by a signal. Never touch a QML item or a `QObject` of the UI thread from a worker.
- Proposing a feature or a dependency: say what it costs to run, to build and to maintain, and what it gives.
- After a change on a screen or a hot path, run `scripts/bench.py`; to find the cause of a hitch, the `profile` preset and the `qt-qml-profiler` skill.

## Commands

- Before every push: `scripts/ci-local.sh` (lint and tests in the image CI runs in, `ci/Dockerfile`; needs podman). A pass
  there is a pass in CI, and a CI failure reproduces there. The tools on this machine are newer than the image's, so their
  results (Qt 6.12, GCC 16) are not CI's. `scripts/ci-local.sh --build` rebuilds the image after a change to
  `ci/Dockerfile` or `requirements-dev.txt`, and `scripts/ci-local.sh --push` publishes it for CI and pins its digest in the workflows (commit that change; login: see the script).
- Lint: `scripts/lint.sh` (builds the `ci` preset in `build/ci` when needed, then deps, format, tidy, clazy, qml)
- Test: `scripts/test.sh` (the Qt tests and the repo tests, on the same build)
- Build a release: `scripts/build.sh <version>` (the Flatpak into `dist/`, started once to check it: `scripts/check-flatpak.sh`). Signing and the update files are the release's job (`scripts/sign-release.sh`). Install on this device: `./build.sh install`.
- Single checks: `scripts/check.sh deps|format|fix|tidy|clazy|qml|test|repo|coverage` (`build/dev` by default, `BUILD=`
  for another).

Run lint and tests before proposing a commit. Report failures; do not hide them.

### Build and test

- Flatpak: `./build.sh install` builds and installs on the device; `./build.sh` writes the single-file
  installer `vaata.flatpak`. Developer loop inside the SDK (after a one-time
  `flatpak run org.flatpak.Builder --user --stop-at=vaata --state-dir=$HOME/.cache/vaata-fb build-dir io.github.figachit.Vaata.yml`; if the project is on another drive than `$HOME`, use
  `--state-dir=$PWD/.flatpak-builder`, as `build.sh` does; on NTFS, exFAT or FAT, put `build-dir` and the state dir under
  `$HOME/.cache` instead):
  `flatpak build --filesystem=$PWD build-dir sh -c "cd $PWD && PKG_CONFIG_PATH=/app/lib/pkgconfig cmake --preset dev && cmake --build --preset dev && ctest --preset dev"`.
- Plain CMake (needs Qt 6.5+ with Qt Multimedia, libmpv, FFmpeg dev packages) with the presets in `CMakePresets.json`:
  `cmake --preset dev && cmake --build --preset dev && ctest --preset dev` (builds in `build/dev`).
  Other presets: `ci` (-Werror, sanitizers, coverage, no QML cache), `asan` (ASan+UBSan), `tsan`, `coverage`, `profile` (perf/hotspot/heaptrack),
  `release`. ccache and mold are used when installed.
- Layout: `scripts/layout-audit.py` walks the real screens at every interface size and lists text that is cut, squeezed or
  drawn over other text, and the warnings the app logs on the way; run it after changing a screen. `tests/qml/tst_layout.qml` does the same for the gallery in CI.
- Memory: `scripts/soak.py` uses the app for 20 minutes (`--minutes`) and fails when its memory keeps growing. Local only, by
  hand: after a change to caches, pictures, the player or how pages are made and dropped.
- Speed: `scripts/bench.py` times the busiest moments on 1000 titles (release build) and compares with this machine's
  baseline: `--save` on `next` first, then run it on the change. Local only. All three need `kwin_wayland` and ffmpeg.
- App test script: `vaata --windowed --script "wait 2000; key Down; key Return; shot /tmp/a.png; quit"`.

## Branches (strict)

- Base work on `next`; topic branches are `<type>/<short-topic>`.
- Open pull requests against `next`, as a draft (`gh pr create --draft`) while not ready: a draft is not checked.
- Never push to `main` or `next` directly. Never force-push shared branches.
- Never open a PR against `main` unless the user says "hotfix". Hotfix branches
  are `hotfix/<topic>`, start from `main` and contain only the minimal fix.
- Never merge, close or approve pull requests.
- After a release or hotfix on `main`, remind the user that a back-merge is
  pending (CONTRIBUTING.md, "Back-merge"). It must be a merge commit.

## Commits and PR titles

- Conventional Commits: `<type>(<scope>)<!>: <description>`.
- Types: feat, fix, perf, revert, docs, refactor, test, build, ci, chore, style.
- Imperative, starts lowercase, no trailing period, max 72 characters.
- Breaking change: `!` in the title and a paragraph starting "BREAKING CHANGE:"
  at the end of the PR description. Ask the user first.
- One logical change per PR.

## Never touch

- Versions come only from git tags created by CI. Do not edit version fields
  (`VAATA_VERSION_STRING` and `project(VERSION)` in `CMakeLists.txt`, the metainfo release line),
  `release.config.cjs` or CHANGELOG.md.
- Never create, move or delete tags or releases.

## CI and security

- Change `.github/workflows/` only when the task is about CI.
- Never add `pull_request_target`, comment-triggered builds, or `workflow_run`
  jobs that check out pull request code.
- Never print, request or commit secrets or signing files.

### CI minutes

GitHub bills every job minute while the repository is private (2000 a month on the free plan). Keep CI cheap: one run
and one build per push (`checks.yml`), only the repo tests for docs-only changes (its Scope step), ccache in the setup
action, clang-tidy and clazy (and their install) only when C++ or the build changed, and only on the changed files of a
pull request and the files that include a changed header (`TIDY_BASE`, `scripts/affected_cpp.py`; a changed `CMakeLists.txt` means all), and not on a file already found clean with the same headers (`scripts/lint_cache.py`, kept in `build/ci/lint-cache` and in `actions/cache`, saved also when a run fails or times out; `LINT_CACHE=0` checks everything). clang-tidy's static analyzer is about 40% of its time, so a pull request runs it only on the .cpp files it changed; the others get the other checks (`scripts/check.sh tidy` without `TIDY_BASE` runs everything). No scheduled runs. A pull request sees only
its own caches and those of the branch it goes into, so a merge of code into `next` runs the build and the linters (not the tests) to keep them warm. Batch small changes into one pull
request and push once, not after each edit (an older run of the same pull request is cancelled, but it was already
billed from its start). A new job that builds must run in the CI image (`container:` with the pinned digest, plus `./.github/actions/ccache`; `scripts/check.sh deps` checks it;
a job without a toolchain says `# no toolchain` on its line), and every job sets `timeout-minutes` (`tests/repo`
checks it). The full tests (`full-tests.yml`) run in the CI image on Ubuntu (the image is Linux only, so `FULL_TEST_OS` can't add another system).

## Adding a dependency

A new Qt module (`find_package(Qt6 ... COMPONENTS ...)`) or library (`pkg_check_modules`) goes in all of these, in
the same commit:
- `CMakeLists.txt`: the component and the `target_link_libraries` of the targets that use it.
- `ci/Dockerfile` (the image the Checks job runs in): a Qt module in the `aqt install-qt ... -m` list, a library's `-dev`
  package in `apt-get install`. Then run `scripts/ci-local.sh --push` to rebuild and publish it.
- `io.github.figachit.Vaata.yml`: nothing for Qt modules in the KDE runtime; anything else is a new module there.
- This file, Build and test: the packages a plain CMake build needs.

`scripts/check.sh deps` checks the first two (no build needed). It runs in CI first and in the pre-push hook;
run it yourself after touching `CMakeLists.txt`.

## Code checks

Run `scripts/lint.sh` and `scripts/test.sh` (or single checks with `scripts/check.sh`) before committing. CI
(`checks.yml`) runs the same on pull requests, in one job and one build (the `ci` preset: Debug, -Werror, ASan + UBSan,
coverage, no QML cache, so the tests run under the sanitizers too), and every check must pass; fix everything it
reports, also findings in code you didn't touch. If a tool is missing (clazy, clang-format 23.1.5), install it rather
than skip the check. `main` is not checked again after a merge. The coverage number is in the summary of each Checks
run (never a gate); the HTML report (`coverage.yml`) only runs when started by hand. A local `ci` build inside the
Flatpak SDK reports leaks in the KDE platform theme plugin (`tst_input`); that is the sandbox, not CI.
- Warnings: `-Wall -Wextra` on our targets, errors in CI (`ci` preset). Fix them rather than silencing.
- clazy: Qt checks, `level0,level1` without `qstring-ref` (it suggests Qt 5 API).
- Sanitizers: `tsan` is local only (Qt isn't built with TSan, so CI would see false alarms inside Qt). A TSan
  false alarm from an uninstrumented library goes in `tests/sanitizers/tsan.supp` with a reason.
- C++ formatting: `.clang-format` (WebKit-based, 130 columns), with clang-format 23.1.5 exactly (other
  versions format differently). All developer tools, pinned: `requirements-dev.txt`, installed as in `README.md`.
- Git hooks: `lefthook.yml`. Once per clone: see `README.md`, Set up a development machine.
  Commits then format their C++ files automatically, a commit message must be a Conventional Commit, and a push with
  unformatted code or a dependency CI doesn't install is refused.
- Claude Code: `.claude/settings.json` formats each C++ file Claude edits right after the edit
  (`scripts/claude-format-hook.sh`, clang-format 23.1.5; without it, a note says the file wasn't formatted).
- clang-tidy: `.clang-tidy` (bugprone, analyzer, performance), the version pinned in `requirements-dev.txt`
  (from 22 on it skips Qt's headers: less than half the time; its new checks are off until we want them). Needs `compile_commands.json` (on by default).
- qmllint: `.qmllint.ini`; runs the `all_qmllint` build target, and any warning fails. Unqualified access is
  off because the C++ objects are context properties. For a lookup that is dynamic on purpose, end the line
  with `// qmllint disable <category>`; for a clang-tidy false alarm, `// NOLINT(<check>): reason`.
- No qmlformat: it can't keep the compact QML style below.

- Tests: `tests/tst_screens.cpp` starts the real `Main.qml` on a small library and drives it with keys; a new page goes
  in its `pagesOpenAndClose`. Each `tests/qml/tst_*.qml` is a ctest of its own (`ctest -R qml_tst_button`), and a QML warning fails it: a test
  that means to cause one calls `ignoreWarning()`. Break the code once to see a new test fail. A parser of outside input
  gets a sample in `tests/tst_damagedinput.cpp`; work that could lose watch state when cut off, a case in
  `tests/tst_interruptedscan.cpp`.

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
- Comments: as few as possible, one short plain line. Only a quirk, a workaround or a deliberate choice the code can't
  show; never what the code does. Same for docstrings and test headers.
- Deliberate choices: when the user makes a specific call about how the app looks, behaves or reads (picks one
  option, overrules a recommendation, rejects a proposal, or states a preference), add one or two lines to
  "Deliberate choices" in `DESIGN.md` in the same commit: what was chosen, and why if they said. When a later call
  replaces one, edit its line. Don't record routine instructions or bug reports.
- Custom controls: never write state logic (hover, pressed, focus, disabled) in a screen. Use `Button` with a tone
  first, `EntryField` for any text, and `Pressable` (the base under Button, KeyCap and FieldAction) when the shape is
  truly different. Add the new control to the gallery in every state (`previewState`), and to the golden image tests
  (`tests/qml/tst_golden.qml`). After a deliberate change to how a control looks, rewrite its pictures with
  `VAATA_UPDATE_GOLDENS=1 ./tst_qml -input ../../tests/qml/tst_golden.qml` (in `build/dev`) and look at them before
  committing.
- Pictures: a picture on screen is a `Picture` (or `RoundedImage`, built on it), never a bare `Image`; test its `shown`,
  not `status === Image.Ready`. Only a copy decoded ahead and never shown is a plain `Image`, marked `// never on screen`
  (`tests/repo/test_pictures.py` checks).
  A picture that won't load shows `PictureFailed` by default; set `failedLook: false` only where the screen draws its own.
- Focus ring of a cover, still or tile: `FocusRing` (3 px outside the edge). A list row's ring stays its own border
  (`Theme.ringRow`, `Theme.ringRowWidth`).
- Fades: `Fade on opacity { duration: … }`, never a hand-made `Behavior on opacity` (`tests/repo/test_fades.py`). A fade
  keeps its time with Reduce motion; `Theme.move()` is for what travels.
- A fill that fades to nothing ends at `Theme.clear`, not `"transparent"`: that is clear black and greys a light wash.
- A tile or row that draws its own look takes clicks through `TapArea` and reads its `hovering`; with a hold for a
  menu, `HoldMouseArea` (built on it). Never `containsMouse && app.hoverAt(...)` by hand (`tests/repo/test_tap_areas.py`).
- Scrolling content (text, a dialog body, a page): `ScrollPane` (`scrollBy(±1)` from the keys, `toTop()`/`toEnd()`),
  never a Flickable with its own clamping and glide.
- A list whose view follows focus: `FocusList` (its own `preferredHighlightBegin`/`End`, `travel:` for the glide;
  `Theme.placeAt`/`toStart` to jump). The glide is cut with Reduce motion (`tests/repo/test_list_travel.py`).
- Text: use `Label { role: … }` (see `DESIGN.md`, Typography; `upper: true` for uppercase), not a `Text` with its own font
  lines. A font of its own (a code, a glyph sized to its shape) is a `Text` marked `// own font: <why>` (`tests/repo/test_text.py`).
- D-pad focus: put a screen's controls in a `FocusGroup` (it finds the neighbour by position) rather than chains of
  `KeyNavigation`, and don't mix the two in one group (see `DESIGN.md`, Every input).
- Dialogs: build on `Dialog` (a confirmation goes through `app.confirm`), never lay out buttons in a dialog by hand.
  The actions are `[{text, action}]`, the main one first and Cancel (`action: null`) last; `DialogActions` places them.
- Durations and corners: `Theme.dur` and `Theme.shape`, never a number (`tests/repo/test_loose_values.py` checks).
- Whole pixels: any size, offset or space in the UI is a whole (even) pixel at every screen and text size. See
  `DESIGN.md`, Whole pixels.
- Asked for design variants or options: make a preview page (an artifact) with the options, each in its real states
  and with a short note, so they can be compared and chosen. Don't only describe them in text.
- UI changes: look at real screenshots of the changed screen before saying it is done, at Deck and TV size and at the
  largest text size. Try extreme content in every field that shows data: very long text, one very long word, empty and
  missing text, other scripts; zero, negative and very large numbers; missing, very old and future dates; zero and
  very long times. Nothing may be cut without an ellipsis, overlap, show "NaN", "undefined" or "-1", or break the focus.

## Before you finish

- [ ] Branch based on `next` (or `main` for an explicit hotfix)
- [ ] `scripts/lint.sh` and `scripts/test.sh` pass
- [ ] UI changes looked at on screenshots, with extreme content
- [ ] Commit messages and PR title are Conventional Commits
- [ ] PR description says what changed, why and how it was tested
