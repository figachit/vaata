# Settings, Search Header and Hover Hints Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The small fixes in the spec: Remove button look, sidebar width, no OpenSubtitles note, "Use defaults" per section, a key notice instead of the dot, a frosted Search header, and tooltips for hold actions.

**Architecture:** Mostly QML; each task is independent. New files `qml/HoverHint.qml` and a tooltip test; rows in `Settings.qml` gain `reset`.

**Tech Stack:** Qt 6 Quick, `QtQuick.Templates`, Qt Quick Test.

**Spec:** `docs/superpowers/specs/2026-12-02-settings-search-and-hover-hints-design.md`

## Global Constraints

- No new dependency; whole pixels (`Theme.px()` / `pad()`); `qsTr()`; compact QML; guard `isAutoRepeat` on A actions.
- `DESIGN.md` and `CHANGELOG.md` (`[Unreleased]`) in the same commit as the behaviour.
- Commits: `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com` with the session attribution lines; never commit `.claude/settings.json`; no push.
- Tests: `cmake --build --preset dev && ctest --preset dev`; QML suite: `QT_QPA_PLATFORM=offscreen build/dev/tst_qml` (read its `^FAIL` and `Totals` lines; a filter argument does not work). New QML files go in the `foreach` list in `CMakeLists.txt` and `tests/qml/qmldir`.
- App checks run offscreen with `XDG_*` in a new scratchpad folder; never a visible window.
- After the last task, `./build.sh install` in the background and confirm `Installed.`

## Review Focus

- "Use defaults" with rows whose default is computed (Fullscreen, fonts, languages): each row resets to its own default, nothing else changes, and the button disappears afterwards (Task 2).
- The key notice while the key is missing, rejected, offline, or fixed while Home is under Settings: it appears and goes at the right time and its action lands on the key row (Task 3).
- The frosted Search header with the keyboard shown and hidden, and a long result list: the grid's first row is reachable and not hidden, ▲ from it still reaches the header (Task 4).
- Tooltips never show with keys, controller or touch, never over a dialog, and go when a hold starts (Task 5).
- The sidebar at the largest Interface size on the Deck and on a TV: no name past its highlight (Task 1).

---

### Task 1: Remove button, sidebar width, subtitles note

**Files:** Modify `qml/FormRow.qml`, `qml/Settings.qml`, `tests/qml/tst_formrow.qml`, `CHANGELOG.md`.

- [ ] **Step 1: Failing tests** in `tst_formrow.qml`: `test_removeIsRedWhenKeyFocused` (set `list.onRemove`-like state: give the test list the property, `keyInjector.mouseActive = false`; the Remove button's `background.color` equals `Theme.dangerFill`, its `danger` is true); `test_removeIsACircle` (button `width === height` and both even). Run → FAIL.
- [ ] **Step 2: Implement.** In the Remove `Button` set `danger: selected` (the key-lit state) and make `implicitWidth` equal `implicitHeight` (the size is a whole even pixel: `Theme.even(...)`). Remove the `note: qsTr("From OpenSubtitles.com")` of the Online subtitles section. Sidebar: `width: Math.max(Theme.px(300), widest label + the row's icon and padding + Theme.px(24))`, measured once per text size change with `TextMetrics` (not in a binding that rewrites the text), and the divider and pane follow it.
- [ ] **Step 3:** All tests, `all_qmllint` (only the 10 known warnings), format. Offscreen shots at `Theme.textScale` Larger of the sidebar. Commit `fix(ui): Remove button look, sidebar width, subtitles note`.

### Task 2: "Use defaults" per section

**Files:** Modify `qml/Settings.qml`, `qml/FormList.qml`, `tests/qml/tst_formlist.qml`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:** Rows with `changed()` also give `reset()`. `FormList` gains `signal upFromTop()` (▲ on the first row). `Settings` computes `readonly property bool sectionChanged` (any row of `page.current.rows` with `changed && changed()`) and `function resetSection()` (confirm, then each changed row's `reset()`, then a toast).

- [ ] **Step 1: Failing tests** in `tst_formlist.qml`: `test_upFromTopSaysSo` (▲ on row 0 emits `upFromTop`, ▲ on row 1 does not, and the index moves).
- [ ] **Step 2: Implement** `upFromTop`. In `Settings.qml` add `reset` to each of the 26 rows that have `changed:` (set the property to the default their `defaultText` names; `Fullscreen` uses `app.toggleFullScreen()` only if it is off). A `Button` "Use defaults" at the right of the section title (`visible: page.sectionChanged`), `onActivated: page.resetSection()`, `Keys.onDownPressed: rowList.forceActiveFocus()`; `rowList.onUpFromTop` focuses it when visible. `resetSection` asks with `app.confirm(qsTr("Reset %1 to defaults?").arg(title), <labels of the changed rows, one per line>, [Reset, Cancel])`.
- [ ] **Step 3: Verify.** Offscreen run: change the Accent colour and Reduce motion, open Appearance: the button shows; reset: both are back and the button is gone; Online subtitles (no changes) shows none. Commit `feat(ui): Use defaults for a Settings section`.

### Task 3: The key notice

**Files:** Modify `qml/HomeNotices.qml`, `qml/Home.qml`, `qml/Main.qml`, `qml/Settings.qml`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:** `app.openSettings(rowId)` (optional argument); Settings rows may carry `id: "tmdbKey"`; `Settings` has `property string startRow` and, once built, selects the section and row with that id and focuses the row list.

- [ ] **Step 1:** Remove the `keyBadge` dot from `Home.qml`.
- [ ] **Step 2:** A pill in `HomeNotices` (`visible: library.tmdbKeyStatus === "none" || "invalid"`, text `qsTr("Add a TMDB key to get covers and info")` or `qsTr("Your TMDB key was not accepted")`), clickable and reachable with ▲ from the row like the drive pill; A or a click calls `app.openSettings("tmdbKey")`.
- [ ] **Step 3:** `Main.openSettings(rowId)` pushes Settings with `startRow`; Settings finds the row (give "TMDB API key" `id: "tmdbKey"`), sets `section` and `keepIndex`, focuses `rowList`.
- [ ] **Step 4: Verify.** Offscreen run with no key: the pill shows, A opens Settings, Titles and artwork, on the key row (shot); with a key set the pill is gone. Commit `feat(ui): a notice for the missing TMDB key instead of the red dot`.

### Task 4: Frosted Search header

**Files:** Modify `qml/Search.qml`, `DESIGN.md`, `CHANGELOG.md`.

- [ ] **Step 1:** Wrap the keyboard/field/recent/filters block (`top`) in a frosted bar: a `GlassPanel` (`sourceItem` the grid, `sourceRect` the bar's area) behind it, sized to `top`'s height plus the margins. The `CoverGrid` runs from the page top (`anchors.top: parent.top`) with `topMargin`/`headerMargin` so its first row starts under the bar (use the grid's `header` or `topMargin` so scrolling passes under it).
- [ ] **Step 2: Verify.** Offscreen shots of Search with the keyboard shown and hidden, with results (a wide library from `testdata/library`) before and after scrolling; ▲ from the first row still reaches the header; Escape and typing from the grid still work. Commit `feat(ui): a frosted header on Search`.

### Task 5: Hover hints for holds

**Files:** Create `qml/HoverHint.qml`, `tests/qml/tst_hoverhint.qml`. Modify `qml/CoverGrid.qml`, `qml/ImmersiveRow.qml`, `qml/CategoryBar.qml`, `qml/Details.qml`, `CMakeLists.txt`, `tests/qml/qmldir`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:** `HoverHint { text: string; target: Item }`: shows a pill with `text` under the pointer after 800 ms of the pointer resting inside `target`, only while `keyInjector.mouseActive`; hides on leave, press, key or `mouseActive` false.

- [ ] **Step 1: Failing tests:** `test_showsAfterTheDelay` (move in, wait 900 ms: `shown`), `test_notBefore` (400 ms: not), `test_hidesOnLeave`, `test_hidesOnPress`, `test_neverWithKeys` (`mouseActive` false: not even after the delay), `test_resetsWhenItMoves` (moving restarts the delay). Run → FAIL.
- [ ] **Step 2: Implement** on `T.ToolTip` (own `contentItem` and `background` in the app's tokens: `Theme.glass`, caption text). Place: posters in `CoverGrid` and `ImmersiveRow` ("Hold for menu"), category tabs ("Hold for sort and filter"), season tabs ("Hold for season actions"), episode tiles ("Hold for menu"). `DESIGN.md`: tooltips name what a hold does, nothing else.
- [ ] **Step 3: Verify.** All tests and lint; a GPU-rendered shot of a tooltip over a poster using `dbus-run-session -- kwin_wayland --virtual --width 1280 --height 800 --socket <name> --exit-with-session <script>` with the script outside the repo. Commit `feat(ui): hover hints for what a hold does`.
- [ ] **Step 4:** `./build.sh install` in the background; confirm `Installed.`
