# Hold Hints and the Mouse's Hint Bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hold entries on the hint bar; a mouse bar over items that have a hold action; the tooltip removed.

**Architecture:** `HintBar` learns `hold` entries and a mouse mode that reads `app.mouseHints`, which `HoldMouseArea` sets while hovered.

**Tech Stack:** Qt 6 Quick, Qt Quick Test.

**Spec:** `docs/superpowers/specs/2026-12-02-hold-and-mouse-hints-design.md`

## Global Constraints

- No new dependency; whole pixels; `qsTr()`; compact QML; `DESIGN.md` and `CHANGELOG.md` in the same commit as the behaviour.
- Commits: `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com` with the session attribution; never commit `.claude/settings.json`; no push.
- Tests: `cmake --build --preset dev && ctest --preset dev`; QML suite `QT_QPA_PLATFORM=offscreen build/dev/tst_qml` (read `^FAIL` and `Totals`). New QML files go in `CMakeLists.txt` and `tests/qml/qmldir`.
- Never run `dbus-run-session` or `kwin_wayland` (it breaks Flatpak's document portal). Offscreen app runs use `XDG_*` in a new scratchpad folder.
- After the last task, `./build.sh install` and confirm `Installed.`

## Review Focus

- The mouse bar over an item, then the pointer leaving to another hold item, to empty space, or a dialog opening: no stale hints left on `app.mouseHints`.
- A key press (or the controller) while the mouse bar shows: it goes at once and the page's bar rules apply.
- The bar's position on Home (top centre on the hero, bottom strip while browsing) with the mouse hints.
- A hold entry's key still sends the plain key, and a page's `hold` hints need no mouse.

---

### Task 1: Hold entries on the bar

**Files:** Modify `qml/HintBar.qml`, `qml/Home.qml`, `qml/Details.qml`, `qml/Search.qml`, `tests/qml/tst_hintbar.qml`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:** A hint is `{ btn, text, hold?: bool }`; `HintBar` shows a dim "Hold" (`qsTr("Hold")`) before the glyph when `hold` is true. `hint(text)` items keep `hintText`; add `readonly property bool isHold`.

- [ ] **Step 1: Failing tests** in `tst_hintbar.qml`: `test_holdEntryShowsTheWord` (a hint with `hold: true` has `isHold` and a visible "Hold" label; one without does not), `test_holdKeepsItsText` (`hintText` unchanged).
- [ ] **Step 2: Implement** in `HintBar.qml`. Add the entries: Home (row: `Hold A: More options`; tabs: replace `A "Hold for sort and filter"` with `Hold A: Sort and filter`; grid), Details (season tabs `Hold A: Season actions`, episodes `Hold A: More options`), Search (grid `Hold A: More options`).
- [ ] **Step 3: Docs and verify.** Tests, lint (only the 10 known warnings), format. Commit `feat(ui): hold entries on the hint bar`.

### Task 2: The mouse's bar

**Files:** Modify `qml/HoldMouseArea.qml`, `qml/HintBar.qml`, `qml/ButtonGlyph.qml`, `qml/Main.qml`, `qml/CoverGrid.qml`, `qml/ImmersiveRow.qml`, `qml/CategoryBar.qml`, `qml/Details.qml`, `tests/tst_qml.cpp` (`app.mouseHints` in `AppStub`), `tests/qml/tst_holdmouse.qml`, `tests/qml/tst_hintbar.qml`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:** `app.mouseHints: var` (list, default `[]`) in `Main.qml`. `HoldMouseArea { property string clickText; property string holdText }`. `ButtonGlyph` draws `btn` of `click`, `hold` (text "Hold click") or `right` ("Right-click") as a pill in the keyboard look when `mode === "mouse"` (`keyInjector.mouseActive`).

- [ ] **Step 1: Failing tests.** `tst_holdmouse`: `test_hoverSetsMouseHints` (pointer over: `app.mouseHints` has three entries with the area's words), `test_leavingClearsThem`, `test_leavingToAnotherAreaKeepsTheNewOnes` (moving from area A to area B ends with B's hints), `test_noHintsWithKeys` (`mouseActive` false). `tst_hintbar`: `test_mouseBarShowsMouseHints` (`mouseActive` true and `app.mouseHints` set: the bar is shown with those hints even if `hintsShown` is false; with the list empty it is hidden), `test_mouseBarGoesWithAKey`.
- [ ] **Step 2: Implement.** `HoldMouseArea`: on `containsMouse` true set `app.mouseHints` (only while `keyInjector.mouseActive`), on false clear it when it is still this area's (compare a token). `HintBar.shown`: `keyInjector.mouseActive ? app.mouseHints.length > 0 : (always || app.hintsShown)`; its model is `app.mouseHints` in mouse mode. Set `clickText`/`holdText` at the uses: poster "Open"/"More options", category tab "Show"/"Sort and filter", season tab "Show"/"Season actions", episode "Play"/"More options".
- [ ] **Step 3: Verify.** Tests, lint, format; an offscreen shot of the pills drawn in a test window (`grabImage`). Commit `feat(ui): the mouse gets the hint bar over items with a hold action`.

### Task 3: Remove the tooltip

**Files:** Delete `qml/HoverHint.qml`, `tests/qml/tst_hoverhint.qml`. Modify `qml/CoverGrid.qml`, `qml/ImmersiveRow.qml`, `qml/CategoryBar.qml`, `qml/Details.qml`, `CMakeLists.txt`, `tests/qml/qmldir`, `tests/tst_qml.cpp` (the `pointerMoved` stub signal), `DESIGN.md`, `CHANGELOG.md`.

- [ ] **Step 1:** Remove the `HoverHint` lines, the files, the module and test-list entries, the stub signal. In `DESIGN.md` replace the "Hover hints name what a hold does" and "Button hints are for keys only" lines with one rule: key hints for keys, controller and remote; the mouse gets the bar only over an item with a hold action. `CHANGELOG.md`: the tooltip entry becomes the hint bar one.
- [ ] **Step 2: Verify.** `grep -rn HoverHint qml src tests docs` is empty apart from history; all tests, lint, format, docs; commit `refactor(ui): remove the hover tooltip`.
- [ ] **Step 3:** `./build.sh install`; confirm `Installed.`
