# AGENTS.md

Rules for AI coding agents. They are mandatory: if a request conflicts with them, stop and ask. Humans: see
CONTRIBUTING.md.

## Project

Controller-first movie and TV library for the Steam Deck (Gaming Mode), a per-user Flatpak. Qt 6.11 (KDE runtime) with
Qt Quick, libmpv, FFmpeg, SQLite, TMDB and OpenSubtitles.

- `src/core`: scanner, filename parser, NFO, TMDB client, image cache, SQLite library (`Library` is `library` in QML),
  settings (`AppSettings` is `settings`). Built as `vaata_core`, shared with the tests.
- `src/player`: `MpvItem` (libmpv in Qt Quick), trailers (yt-dlp). `src/input`: gamepad (SDL3), HDMI-CEC, key injection.
  `src/subs`: OpenSubtitles.
- `qml/`: the UI. `Theme.qml` holds colors, sizes, fonts and `Theme.px()`.
- `tests/`: Qt Test (`tst_*.cpp`, registered in `CMakeLists.txt`) and Qt Quick Test (`tests/qml/`). `tests/repo/`:
  Python tests of the workflows, the scripts and the code rules.

## Priorities

Responsive first, then smooth, then light (`DESIGN.md`, Priorities).

- A press answers at once. Slow work gets an optimistic result, else a loading indicator. Never a half-ready screen.
- Nothing slow on the UI thread: files, big queries, decoding and parsing go to a worker (`QtConcurrent`, as in
  `src/core`) and come back by a signal. A worker never touches a QML item or a `QObject` of the UI thread.
- Saving is slow too: `QSettings` and `QSaveFile` wait for the disk, up to 170 ms. A setting goes through `AppSettings`,
  which keeps it in memory and saves it in the background. Any other file is saved on a worker.
- Proposing a feature or a dependency: say what it costs to run, build and maintain, and what it gives.
- After a change on a screen or a hot path, run `scripts/bench.py`. To find a hitch: the `profile` preset and the
  `qt-qml-profiler` skill.

## Commands

| Command | For |
|---|---|
| `scripts/ci-local.sh` | Lint and tests in CI's image (podman). **Before every push.** `--build` after a change to `ci/Dockerfile` or `requirements-dev.txt`, `--push` to publish the image and pin its digest in the workflows |
| `scripts/lint.sh`, `scripts/test.sh` | The same on this machine, in `build/ci`. Newer tools than CI's give other results |
| `scripts/check.sh deps\|format\|fix\|tidy\|clazy\|qml\|test\|repo\|coverage` | One check, in `build/dev` (`BUILD=` for another) |
| `./build.sh install` | Build the Flatpak and install it here |
| `scripts/build.sh <version>` | The release Flatpak, into `dist/` |
| `cmake --preset dev && cmake --build --preset dev && ctest --preset dev` | Plain build. Needs Qt 6.5+ with Multimedia, libmpv and FFmpeg |
| `vaata --windowed --script "wait 2000; key Down; key Return; shot /tmp/a.png; quit"` | Drive the app |

Other presets: `ci` (-Werror, sanitizers, coverage), `asan`, `tsan`, `coverage`, `profile`, `release`.

Run lint and tests before proposing a commit. Report failures, don't hide them.

By hand, only local (they need `kwin_wayland` and ffmpeg):

- `scripts/layout-audit.py`: text that is cut, squeezed or overlapping, at every interface size. After changing a
  screen.
- `scripts/bench.py`: the busiest moments with 1000 titles. `--save` on `next` first, then run it on the change.
- `scripts/soak.py`: 20 minutes of use, fails when memory (also graphics memory) keeps growing, and shows which kind
  grew. After a change to caches, pictures, the player or how pages are made and dropped.

## Branches (strict)

- Base work on `next`. Topic branches are `<type>/<short-topic>`.
- Pull requests go against `next`, as a draft while not ready (a draft is not checked).
- Never push to `main` or `next` directly. Never force-push shared branches.
- Never open a pull request against `main` unless the user says "hotfix": `hotfix/<topic>` from `main`, with only the
  minimal fix.
- Never merge, close or approve pull requests.
- After a release or hotfix on `main`, remind the user of the back-merge (CONTRIBUTING.md, "Back-merge").

## Commits and PR titles

- Conventional Commits: `<type>(<scope>)<!>: <description>`, imperative, starts lowercase, no period at the end, max 72
  characters.
- Types: feat, fix, perf, revert, docs, refactor, test, build, ci, chore, style.
- Breaking change: ask the user first. `!` in the title, and a paragraph starting "BREAKING CHANGE:" at the end of the
  PR description.
- One logical change per PR.

## Never touch

- Versions, `release.config.cjs`, CHANGELOG.md: versions come from git tags that CI makes (`VAATA_VERSION_STRING` and
  `project(VERSION)` in `CMakeLists.txt`, the metainfo release line).
- Tags and releases: never create, move or delete them.

## CI and security

- Change `.github/workflows/` only when the task is about CI.
- Never add `pull_request_target`, comment-triggered builds, or `workflow_run` jobs that check out pull request code.
- Never print, request or commit secrets or signing files.

### CI minutes

GitHub bills every job minute while the repository is private, so keep CI cheap:

- One run and one build per push (`checks.yml`). Docs-only changes run just the repo tests. No scheduled runs.
- Push once, not after each edit: a cancelled run is billed too.
- A pull request runs clang-tidy and clazy only on changed files and what includes them (`TIDY_BASE`,
  `scripts/affected_cpp.py`), and skips files already found clean (`scripts/lint_cache.py`; `LINT_CACHE=0` checks all).
- A new job that builds runs in the CI image (`container:` with the pinned digest, plus `./.github/actions/ccache`). A
  job without a toolchain says `# no toolchain` on its line. Every job sets `timeout-minutes`.

## Adding a dependency

In one commit:

- `CMakeLists.txt`: the component and the targets that use it.
- `ci/Dockerfile`: a Qt module in the `aqt install-qt ... -m` list, a library's `-dev` package in `apt-get install`.
  Then `scripts/ci-local.sh --push`.
- `io.github.figachit.Vaata.yml`: a new module, unless it is a Qt module of the KDE runtime.
- `README.md`, Set up a development machine: the package.

`scripts/check.sh deps` checks the first two.

## Code checks

- Every check must pass, also for findings in code you didn't touch. Install a missing tool, don't skip its check.
- Fix warnings rather than silencing them. A false alarm: `// NOLINT(<check>): reason`, `// qmllint disable <category>`,
  or `tests/sanitizers/tsan.supp` with a reason.
- clang-format is 23.1.5 exactly. All tools are pinned in `requirements-dev.txt`.
- No qmlformat: it can't keep the compact QML style.
- A `ci` build in the Flatpak SDK reports leaks in the KDE theme plugin (`tst_input`). That is the sandbox, not CI.

### Tests

- New logic needs a test. Break the code once to see it fail.
- `tests/tst_screens.cpp` drives the real `Main.qml` with keys. A new page goes in its `pagesOpenAndClose`.
- `tests/qml/tst_*.qml` are a ctest each (`ctest -R qml_tst_button`). A QML warning fails them, unless the test calls
  `ignoreWarning()`.
- A parser of outside input gets a sample in `tests/tst_damagedinput.cpp`. Work that could lose watch state when cut off
  gets a case in `tests/tst_interruptedscan.cpp`.

## Reviews with the Qt skills

Before committing a larger change, run `qt-cpp-review` and `qt-qml-review` from
https://github.com/TheQtCompanyRnD/agent-skills on the diff. Both only read. Check each finding against the code, and
skip pure style rules.

## Conventions

### Code

- Comments: as few as possible, one short plain line, only for a quirk, a workaround or a choice the code can't show.
  Never what the code does. The same for docstrings and test headers.
- Database: add a new `step(N, {...})` in `Database::migrate()`, never change an old one.
- Watch state survives rescans, moves and unplugged drives (`missing=1` hides, never deletes).
- User-facing text goes through `tr()` or `qsTr()`, short and plain.
- QML: compact one-line objects are fine. Qualify outer lookups with an id (`page.x`). Guard `isAutoRepeat` on A and
  Return, and handle both `Keys.onReturnPressed` and `Keys.onEnterPressed`.

### Docs

- Only what a reader needs, in short plain sentences. No history, no explaining what the code shows. US spelling.
- No em dashes and no filler words ("in order to", "utilize", "seamless").
- Deliberate choices: when the user picks an option, rejects a proposal or states a preference about how the app looks,
  behaves or reads, add a line to "Deliberate choices" in `DESIGN.md` in the same commit: what, and why if they said. A
  later call replaces the line. Not for routine instructions or bug reports.

### Interface

Use the shared parts. `tests/repo` checks most of these.

| For | Use | Not |
|---|---|---|
| A control | `Button` with a tone first, `EntryField` for text, `Pressable` for a truly different shape | Hover, pressed, focus or disabled logic in a screen |
| A picture | `Picture` or `RoundedImage`, and test its `shown`. `failedLook: false` only where the screen draws its own | A bare `Image`, except one decoded ahead, marked `// never on screen` |
| The focus ring of a cover or tile | `FocusRing`. A list row uses `Theme.ringRow` | A ring of its own |
| A fade | `Fade on opacity`. It keeps its time with Reduce motion | `Behavior on opacity` |
| Movement | `Theme.move()`, so Reduce motion can cut it | |
| A fill that fades to nothing | `Theme.clear` | `"transparent"`, which is clear black and turns grey |
| Clicks on a tile or row | `TapArea` and its `hovering`, `HoldMouseArea` for a hold | `containsMouse` |
| Scrolling content | `ScrollPane` | A Flickable with its own glide |
| A list that follows focus | `FocusList` (`travel:`), `Theme.placeAt` or `toStart` to jump | |
| Text | `Label { role: ... }`, `upper: true` for uppercase | `Text`, except one marked `// own font: <why>` |
| D-pad focus | `FocusGroup` | `KeyNavigation` in the same group |
| A dialog | `Dialog` with `[{text, action}]`, main action first, Cancel (`action: null`) last. `app.confirm` to confirm | Buttons laid out by hand |
| Durations and corners | `Theme.dur`, `Theme.shape` | A number |
| Sizes | Whole, even pixels (`DESIGN.md`, Whole pixels) | |

- A new control goes in the gallery in every state (`previewState`) and in `tests/qml/tst_golden.qml`. After a
  deliberate change of its look, rewrite the pictures with `VAATA_UPDATE_GOLDENS=1 ./tst_qml -input
  ../../tests/qml/tst_golden.qml` (in `build/dev`) and look at them.
- Design options: make a preview page (an artifact) with each option in its real states and a short note, so they can be
  compared.
- UI changes: look at real screenshots at Deck and TV size and at the largest text size, with extreme content: very long
  text, one very long word, missing text, other scripts; zero, negative and huge numbers; missing, very old and future
  dates; zero and very long times. Nothing may be cut without an ellipsis, overlap, show "NaN", "undefined" or "-1", or
  break the focus.

## Before you finish

- [ ] Branch based on `next` (or `main` for an explicit hotfix)
- [ ] `scripts/lint.sh` and `scripts/test.sh` pass
- [ ] UI changes looked at on screenshots, with extreme content
- [ ] Commit messages and PR title are Conventional Commits
- [ ] PR description says what changed, why and how it was tested
