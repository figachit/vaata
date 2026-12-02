# Pop-out Select and Viewing Distance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One pop-out `Select` for every named choice in Settings, and Viewing distance and Interface size in place of Display and Text size.

**Architecture:** A new `Select.qml` on `T.ComboBox` is shown by `FormRow` for rows with `options()`; `FormList` opens it from the keys. `DisplayInfo` gains a pure `distanceFor()`; `Main.qml` derives the four distance-driven settings from it.

**Tech Stack:** Qt 6 Quick, `QtQuick.Templates`, Qt Quick Test, Qt Test.

**Spec:** `docs/superpowers/specs/2026-12-02-select-and-viewing-distance-design.md`

## Global Constraints

- No new dependency. Whole (even) pixels via `Theme.px()` / `pad()`; user text through `qsTr()`; compact QML; guard `isAutoRepeat` on A actions.
- `DESIGN.md` (Deliberate choices, row and focus sections) and `CHANGELOG.md` (`[Unreleased]`) in the same commit as the behaviour.
- Commits: `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com` with the session attribution lines; never commit `.claude/settings.json`; no push.
- Tests: `cmake --build --preset dev && ctest --preset dev`; one QML test: `QT_QPA_PLATFORM=offscreen build/dev/tst_qml <Case>::<test>`; new QML files go in the `foreach` list in `CMakeLists.txt` and `tests/qml/qmldir`.
- App checks run offscreen with `XDG_*` in a new scratchpad folder; a visible window is never opened.
- After the last task: `./build.sh install` in the background.

## Review Focus

- A Select opened near the bottom of the Settings list (last visible row) and the list longer than six: it flips or scrolls and the current option is visible (Task 1).
- The list open while the row list rebuilds (a setting changes under it) or the page closes: no stale popup, focus returns to a live row (Task 2).
- B or Escape with the list open closes only the list, not the Settings page (Task 2).
- A saved `handheld` or `tv` before the first start of this version: migrated once, and Auto still works for a fresh install (Task 3).
- Close, Desk and Couch with every Auto and every override of interface size, TV safe area and volume button (Task 3).

---

### Task 1: The `Select` control

**Files:** Create `qml/Select.qml`, `tests/qml/tst_select.qml`. Modify `CMakeLists.txt` (qml module list, test `foreach`), `tests/qml/qmldir`, `qml/IconData.qml` only if no chevron icon exists (check `chevron` first).

**Interfaces:** Produces `Select` (`T.ComboBox`): `property var options` (labels, `model`), `property int currentIndex` (the setting's, never changed by the control itself), `property var colors` (optional, one colour per option), `property string accessibleName`; `signal chosen(int index)`; `function openList()`, `function closeList()`, `readonly property bool listOpen`; the list is `list: ListView` reachable as `select.popup.contentItem`. Focus: `focusPolicy: Qt.NoFocus`; the popup takes focus when open.

- [ ] **Step 1: Failing tests** in `tst_select.qml` (options `["Auto","Default","Large","Larger"]`, current 2): `test_pillShowsValueAndChevron` (text "Large"); `test_clickOpens` (mouseClick pill → `listOpen`, list `currentIndex` is 2); `test_keysMoveAndPick` (open; Down; Return → `chosen` with 3, list closed, `currentIndex` still 2); `test_spacePicks`; `test_escapeClosesOnly` (Escape closes, no `chosen`); `test_clickOutsideCloses`; `test_clickOptionPicks`; `test_focusReturns` (a sibling item had focus before opening; after closing it has focus again); `test_accessible` (`Accessible.role === Accessible.ComboBox`, name = `accessibleName`, description = value); `test_longListScrolls` (12 options: list height is at most 6 rows, `contentHeight` larger); `test_opensAboveNearTheBottom` (Select placed so the list would pass the window's bottom edge: popup `y` is negative); `test_colorDots` (with `colors`, each delegate shows a dot).
- [ ] **Step 2:** Run → FAIL (no `Select`).
- [ ] **Step 3: Implement** `Select.qml` on `T.ComboBox`: `contentItem` is the value text, `indicator` the chevron, `background` the pill (`Theme.fillControl`, hover `fillSelected`, open lit like the focused pill); `popup: T.Popup` (`parent: T.Overlay.overlay`, `closePolicy: CloseOnEscape | CloseOnPressOutside`, modal false, `focus: true`) whose `contentItem` is a `ListView` (`keyNavigationEnabled`, `highlightFollowsCurrentItem`, `clip`) of delegates drawn like a settings row (`fillRow` focus look, whole pixels); position by mapping the pill to the overlay, below it, else above; `height: Math.min(contentHeight, 6 rows)`. Keys in the list: Return, Enter, Space (on release, once) pick; the popup swallows other keys. `chosen(index)` only; the owner changes the setting. `onActivated` is not used.
- [ ] **Step 4:** All tests pass; commit `feat(ui): a pop-out Select`.

### Task 2: Use it in Settings; retire `Segmented`

**Files:** Modify `qml/FormRow.qml`, `qml/FormList.qml`, `qml/Settings.qml`, `tests/qml/tst_formrow.qml`, `tests/qml/tst_formlist.qml`, `tests/qml/tst_rowcontrols.qml`, `tests/qml/qmldir`, `CMakeLists.txt`, `DESIGN.md`, `CHANGELOG.md`. Delete `qml/Segmented.qml`.

**Interfaces:** `FormRow` shows `Select` when `r.options` gives at least 2 options (`segmented` and `maxSegments*` go), `Stepper` for adjustable rows without `options`. Rows may give `optionColors()`. `FormList` gains `function openSelect()` and the A/Enter/Space of a row with options calls it (a plain `adjust(1)` is no longer A's effect on such rows); ◀ ▶ still step.

- [ ] **Step 1: Failing tests.** `tst_formrow`: replace `test_segmentPicks` with `test_selectPicks` (click the pill, click option 1: `calls == ["choose:1"]`, list focus kept); `test_selectRowShowsNoSegments`; keep Stepper tests for rows without `options`. `tst_formlist`: `test_enterOpensSelect` (row with `options`: Return opens, Down + Return picks, `calls == ["choose:1"]`, Escape afterwards does not call `back`), `test_escapeClosesListOnly`, `test_leftStillSteps`, `test_rebuildClosesList` (replace the model while open: list closed, `currentIndex` valid), `test_spaceOpens`. Remove the Segmented parts of `tst_rowcontrols`. Run → FAIL.
- [ ] **Step 2: Implement.** In `FormRow`: the `Segmented` item becomes `Select` (`options: formRow.options`, `colors: r.optionColors ? r.optionColors() : []`, `onChosen: (i) => { formRow.selected(); formRow.r.choose(i) }`); remove `measure`, `segmented`, `maxSegments`, `maxSegmentsWidth`, `segInset`. In `FormList`: `activate()` on a row with `options` calls `openSelect()` (the row's `Select.openList()`); a closed list returns focus to the list. Delete `Segmented.qml` and its test module entries.
- [ ] **Step 3: Settings rows.** Give `options`/`choose` to Info language (labels from `page.languages`) and Accent color (`optionColors` from `Theme.accents`); keep numeric rows. Check every `adjustable` row in `Settings.qml` is either a Select (has `options`) or numeric.
- [ ] **Step 4: Docs.** `DESIGN.md`: Settings rows paragraph (choices are a pop-out select, numbers ‹ value ›, the old side-by-side options are gone) and a Deliberate choice ("a common pop-out for named choices, not a modal"). `CHANGELOG.md`.
- [ ] **Step 5: Verify.** All tests, `all_qmllint` (only the 10 known warnings), format. Offscreen app run: Settings, Appearance, open Text size with A, shot with the list open; Escape leaves Settings open; pick Large. Commit `feat(ui): Settings choices are pop-out selects`.

### Task 3: Viewing distance and Interface size

**Files:** Modify `src/core/DisplayInfo.h`, `src/core/DisplayInfo.cpp`, `src/core/AppSettings.cpp`, `tests/tst_displayinfo.cpp`, `qml/Main.qml`, `qml/Settings.qml`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:**
- `static QString DisplayInfo::distanceFor(const QString &setting, bool detectedTv)`: `setting` if it is `close`, `desk` or `couch`, else `couch` when `detectedTv`, else `close`. `Q_PROPERTY(QString distance READ distance NOTIFY changed)`; `handheld` is removed.
- `AppSettings::migrate()` (constructor): `ui/display` `handheld` → `close`, `tv` → `couch`.
- `Main.qml`: `readonly property string distance: displayInfo.distance`; `tvSafe`, `volumeButton`, Auto interface size and `Theme.densityFor(distance === "close", scale)` follow the spec's table.

- [ ] **Step 1: Failing tests** in `tst_displayinfo.cpp`: `distanceFollowsTheSetting` (`close`, `desk`, `couch` pass through, with either `detectedTv`); `autoFollowsTheScreenCheck` (`auto`/empty/unknown: `true` → `couch`, `false` → `close`); in a settings test (new `tst_settings.cpp` or `tst_library.cpp`): `oldDisplayValuesMigrate` (`handheld` → `close`, `tv` → `couch`, `auto` unchanged, run twice). Run → FAIL.
- [ ] **Step 2: Implement** `distanceFor`, the property, the migration; `Main.qml` bindings: `tvSafe: settings.tvSafeArea === "on" || (settings.tvSafeArea !== "off" && distance === "couch")`; `volumeButton: settings.volumeButton === "on" || (settings.volumeButton !== "off" && distance !== "couch")`; `textSize` Auto: `distance === "couch" ? "large" : "default"`; `density`: `Theme.densityFor(app.distance === "close", Theme.scale)`.
- [ ] **Step 3: Settings.** "Display" row becomes "Viewing distance" (`options` Auto, Close, Desk, Couch; detail "How far you sit from the screen. Auto reads the connected screen: Close on a handheld's own screen, Couch on a TV."); "Text size" row label becomes "Interface size" (same values; detail updated); the About "Using" row shows `displayInfo.distance` and "(set by you)". Update every Auto help line that names a TV or the Deck ("TV safe area", "Volume button").
- [ ] **Step 4: Docs** (`DESIGN.md` Deliberate choices: viewing distance and interface size replace TV/handheld; the table; `CHANGELOG.md`).
- [ ] **Step 5: Verify.** All tests and checks; offscreen run with `XDG` config seeded with `ui/display=handheld` shows Close after the first start (About, Using) and the file now reads `close`. Commit `feat(ui): Viewing distance and Interface size replace Display and Text size`.
- [ ] **Step 6:** `./build.sh install` in the background; confirm `Installed.`
