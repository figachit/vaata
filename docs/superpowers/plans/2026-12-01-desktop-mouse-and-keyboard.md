# Desktop Mouse, Touchpad and Keyboard Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the six desktop problems in the spec: folder removal with arrows, artwork screen speed and jumps, "Use default", season actions, mouse-free hints, touchpad glide.

**Architecture:** Small QML changes per screen, one extracted `FormList.qml` so the Settings key handling can be tested, one C++ event filter (`TouchpadGlide`) for inertia, and a Qt Quick Test harness that loads `ArtworkPicker.qml` against a stub library.

**Tech Stack:** C++20, Qt 6.5+ (6.11 in Flatpak/CI), Qt Quick, Qt Test, Qt Quick Test.

**Spec:** `docs/superpowers/specs/2026-12-01-desktop-mouse-and-keyboard-design.md`

## Global Constraints

- No new dependency; Qt 6.5 or newer.
- Whole (even) pixels via `Theme.px()` / `pad()` / `gap()`; user text through `qsTr()` / `tr()`, short and plain.
- Compact QML style; ids qualify outer lookups; guard `isAutoRepeat` on A actions.
- Controller and touchscreen behaviour on the Deck unchanged except as the spec lists.
- `DESIGN.md` and `CHANGELOG.md` (`[Unreleased]`) change in the same commit as the behaviour.
- Commits: `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com`, with the session's attribution lines. Never commit `.claude/settings.json`. No push.
- Build and test: `cmake --build --preset dev && ctest --preset dev`; one QML test: `QT_QPA_PLATFORM=offscreen build/dev/tst_qml <Case>::<test>`.
- App runs for checks are offscreen, with `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` in a new scratchpad directory.

## Review Focus

- A library folder removed, or the list rebuilt, while the trash is focused: focus lands on a normal row, never a stale trash (Task 2).
- A season tab held with the mouse then released over it: the dialog opens and the release neither presses a dialog button nor changes season again (Task 3).
- A touchpad scroll with fingers resting before lifting: no glide (Task 7).
- A glide on a view whose selection is far off screen: the view stays where it stopped (Task 7).
- The artwork screen left while previews are still arriving: no errors from late previews (Task 4).

---

### Task 0: Commit the work already done

- [ ] **Step 1:** `ctest --preset dev` → `100% tests passed`.
- [ ] **Step 2:** Commit the Space change (`qml/{AudioPanel,Button,Main,Modal,SubtitlePanel}.qml`, `src/input/KeyInjector.*`, the four test files, `CHANGELOG.md`, the interactive-controls spec, and the `DESIGN.md` Space line) as `feat(ui): Space works like Enter on every screen`.
- [ ] **Step 3:** Commit this plan, its spec and the remaining `DESIGN.md` decision lines as `docs: design desktop mouse and keyboard fixes`.

### Task 1: Hints for keys only

**Files:** Modify `qml/HintBar.qml`, `tests/qml/tst_hintbar.qml`, `tests/tst_qml.cpp` (drop `tap`/`tapped` if unused), `DESIGN.md` (the hint bar paragraph near "The hint bar" and any text saying hints are buttons), `CHANGELOG.md`.

**Interfaces:** Produces `HintBar.shown: !keyInjector.mouseActive && (always || app.hintsShown)`; each hint item is a plain `Row` with `readonly property string hintText`; `buttonKeys`, `key` handling and `containmentMask` are removed.

- [ ] **Step 1: Replace the tests**

```qml
function test_hiddenForTheMouse() {
    app.hintsShown = true; keyInjector.mouseActive = true
    verify(!bar.shown)
    keyInjector.mouseActive = false
    verify(bar.shown)
}
function test_hiddenUntilNeeded() { verify(!bar.shown) }
function test_hintsAreText() {
    app.hintsShown = true
    tryVerify(function() { return hint("Remove") !== null })
    verify(hint("Remove").clicked === undefined)
    compare(hint("Remove").Accessible.role, Accessible.StaticText)
}
```

- [ ] **Step 2:** Run `HintBar::` tests → FAIL (shown while mouse active; hint has `clicked`).
- [ ] **Step 3:** Implement. Check `grep -rn "keyInjector.tap\|modelData.key\|key: Qt" qml` and remove `key:` entries in `hints` arrays that only served clicking.
- [ ] **Step 4:** All tests pass. Commit `feat(ui): button hints only for keyboard, controller and remote`.

### Task 2: Remove a library folder with ◀ ▶

**Files:** Create `qml/FormList.qml`, `tests/qml/tst_formlist.qml`. Modify `qml/Settings.qml` (its `rowList` becomes a `FormList`), `qml/FormRow.qml`, `CMakeLists.txt` (qml module list and the test module `foreach`), `tests/qml/qmldir`, `CHANGELOG.md`.

**Interfaces:** `FormList` is a `ListView` over row objects (as `Settings.rows`) owning the `FormRow` delegate, `select(i)`, `activate()`, `keepIndex`, `property bool onRemove`, `signal back()` (◀ with nothing to do, or Escape), and all keys now on `rowList` (including Space acting on release and F2). Settings keeps anchors, model and `onModelChanged`, and sets `onBack: nav.forceActiveFocus()`. `FormRow`'s Remove button gets `selected: formRow.cur && formRow.list.onRemove === true && !keyInjector.mouseActive`.

- [ ] **Step 1: Failing tests** in `tst_formlist.qml`, with a model of one folder row (`adjust` returns false at the first value, `remove` logs) and one plain row:

```qml
function test_leftPastFirstReachesTrash() { keyClick(Qt.Key_Left); verify(list.onRemove); compare(backs.count, 0) }
function test_leftAgainGoesBack()  { keyClick(Qt.Key_Left); keyClick(Qt.Key_Left); verify(!list.onRemove); compare(backs.count, 1) }
function test_rightReturnsToValue() { keyClick(Qt.Key_Left); keyClick(Qt.Key_Right); verify(!list.onRemove); compare(calls, []) }
function test_enterAndSpaceRemove() { keyClick(Qt.Key_Left); keyClick(Qt.Key_Return); keyClick(Qt.Key_Space); compare(calls, ["remove", "remove"]) }
function test_movingLeavesTrash()  { keyClick(Qt.Key_Left); keyClick(Qt.Key_Down); verify(!list.onRemove); keyClick(Qt.Key_Left); compare(backs.count, 1) }
function test_newModelLeavesTrash() { keyClick(Qt.Key_Left); list.model = [plainRow]; verify(!list.onRemove) }
function test_clickLeavesTrash()   { keyClick(Qt.Key_Left); list.select(1); verify(!list.onRemove) }
```

  A value row in the middle of its options must still step on ◀ (`test_leftStepsValue`: `compare(calls, ["adjust:-1"])`, `!list.onRemove`).

- [ ] **Step 2:** Run → FAIL (no `FormList`).
- [ ] **Step 3:** Implement. `onRemove` clears on `currentIndex`, `model` and focus loss. The Settings hint bar shows `[A Remove, B Back]` while `rowList.onRemove`.
- [ ] **Step 4:** All tests pass; offscreen run opens Settings, presses Left on a folder row, shot shows the lit trash. Commit `feat(ui): reach a library folder's Remove with the arrows`.

### Task 3: Season actions dialog

**Files:** Modify `qml/TitleActions.qml`, `qml/Main.qml`, `qml/Details.qml`, `tests/tst_qml.cpp` (`app.confirm` recording, a `library` stub with `setSeasonWatched` and the `fileInfoReady` signal), `CMakeLists.txt`, `tests/qml/qmldir`, `CHANGELOG.md`. Create `tests/qml/tst_seasonmenu.qml`.

**Interfaces:** `TitleActions.seasonMenu(showId: int, showTitle: string, season: var)`; `app.seasonMenu(...)` forwards to it. It does nothing when `season.season < 0`. Otherwise `app.confirm(season.title, showTitle, [ {text: season.watched ? qsTr("Mark season unwatched") : qsTr("Mark season watched"), action}, {text: qsTr("Cancel"), action: null} ])`; the action calls `library.setSeasonWatched(showId, season.season, !season.watched)`.

- [ ] **Step 1: Failing tests:** `test_menuListsTheAction` (title "Season 1", texts `["Mark season watched", "Cancel"]`), `test_watchedSeasonOffersUnwatched`, `test_actionMarks` (stub records `[7, 1, true]`), `test_favoritesHasNoMenu` (season -1: no confirm call).
- [ ] **Step 2:** Run → FAIL (`seasonMenu` missing).
- [ ] **Step 3:** Implement. In `Details.qml`: the tab's `MouseArea` becomes `HoldMouseArea` (click → `goSeason(index)`; held → `goSeason(index)` and the menu for `d.seasons[index]`); `seasonTabs` gets a `HoldAction` for Return/Enter (tap → `episodeList.forceActiveFocus()`, held → menu for `page.season`) and Menu/F10 opening the menu. The season tabs' hints add `{ btn: "☰", text: qsTr("More options") }` when `page.season.season >= 0`. Add a `DESIGN.md` interaction note beside the category tabs' hold.
- [ ] **Step 4:** All tests pass. Offscreen run on `testdata/library/TV`: hold A on a season tab → shot shows the dialog; release leaves it open with nothing chosen; then a mouse hold on another tab does the same for that season. Commit `feat(ui): hold a season tab for its actions`.

### Task 4: "Use default" button and an artwork test harness

**Files:** Modify `src/core/Library.h`, `src/core/LibraryArtwork.cpp`, `tests/tst_library.cpp`, `qml/ArtworkPicker.qml`, `tests/tst_qml.cpp` (`library` stub: `artworkOptions`, `cancelArtworkOptions`, `previewFor`, `hasCustomArtwork`, `setArtwork`, `resetArtwork`, signals `artworkOptionsReady`, `artworkPreviewReady`), `CMakeLists.txt` and `tests/qml/qmldir` (`ArtworkPicker` and every component it needs), `DESIGN.md`, `CHANGELOG.md`. Create `tests/qml/tst_artwork.qml`.

**Interfaces:** `Q_INVOKABLE bool Library::hasCustomArtwork(const QString &type, int id) const`: true when `art_locked != 0`. `ArtworkPicker` gains `property bool custom` (set on open from it, true after `choose`, false after `resetDefault`) and `readonly property alias defaultButton`.

- [ ] **Step 1: Failing C++ test** `customArtworkIsKnown`: on a movie, `QVERIFY(!hasCustomArtwork)`; `setArtwork("movie", id, "poster", "")` → true; `resetArtwork` → false. Run → fails to compile.
- [ ] **Step 2:** Implement; test passes.
- [ ] **Step 3: Failing QML tests** (harness emits 20 posters and 20 backdrops): `test_buttonOnlyWhenCustom`, `test_buttonResets` (click → stub records reset, button hidden, covers row focused), `test_upFromCoversReachesIt` and ▼ returns, `test_upStaysWhenHidden`, `test_choosingShowsIt`, `test_lateAfterClose` (destroy the page, then emit `artworkPreviewReady`; no warnings via `failOnWarning(/./)`).
- [ ] **Step 4:** Implement: a `Button` "Use default" at the right gutter level with the heading (the heading's width stops before it); X hint only while `custom`; the empty-row texts become "No covers found." and "No backdrops found.".
- [ ] **Step 5:** All tests pass. Commit `feat(ui): a Use default button on the artwork screen`.

### Task 5: Artwork mouse jumps

**Files:** Modify `qml/ArtworkPicker.qml`, `tests/qml/tst_artwork.qml`, `CHANGELOG.md`.

- [ ] **Step 1: Failing tests** with the row scrolled so a tile is cut off at the right edge: `test_clickDoesNotScroll` (click the cut tile; after 400 ms `contentX` unchanged), `test_hoverDoesNotScroll`, `test_scrollStays` (set `contentX` away from the current tile, click a visible tile, then wait: no snap back), `test_keysKeepSelectionInView` (after mouse use, ▶ past the edge scrolls so the current tile is inside the margins).
- [ ] **Step 2:** Run. At least one of the first three must FAIL; record which, and use superpowers:systematic-debugging to name the cause. If all pass, reproduce in the app with `--script` clicks before changing anything, and ledger it.
- [ ] **Step 3:** Fix the named cause (suspect: `highlightRangeMode: ApplyRange` acting on a mouse-set `currentIndex`).
- [ ] **Step 4:** All tests pass. Commit `fix(ui): the mouse never moves an artwork row by itself`.

### Task 6: Artwork screen speed

**Files:** Modify `qml/ArtworkPicker.qml` (and what the measurement names), `tests/qml/tst_artwork.qml`, `CHANGELOG.md`. Throwaway harness in the scratchpad.

- [ ] **Step 1: Measure.** Harness: load the page with 60 posters and 60 backdrops of real files on disk, announce 4 previews every 100 ms while moving ▶ every 150 ms; record frame intervals with `FrameAnimation`; print the count over 33 ms, the worst, and `QSG_RENDER_TIMING=1` sync/render times. Offscreen, so it measures CPU-side stalls only; say so in the report. Remove one suspect at a time (shimmer, mask effect, per-tile `Connections`, row animation) and tabulate.
- [ ] **Step 2: Failing test** `test_idlePageStopsAnimating`: after every preview has arrived and images are ready, `shimmerPhase` does not change over 300 ms; `test_shimmerRunsWhilePending`.
- [ ] **Step 3:** Fix: the shimmer animation runs only while a tile is pending, plus whatever Step 1 shows costs a visible stall. Preview saving moves off the UI thread only if measured above 8 ms per file.
- [ ] **Step 4:** Re-measure; ledger before and after. All tests pass. Commit `perf(ui): smoother artwork previews`.

### Task 7: Touchpad glide

**Files:** Create `src/input/TouchpadGlide.h`, `.cpp`. Modify `src/main.cpp` (one instance beside `KeyInjector`), `CMakeLists.txt` (`kinazala_app`), `tests/tst_input.cpp`, `DESIGN.md` (deliberate choice: touchpad scrolling glides), `CHANGELOG.md`.

**Interfaces:**

```cpp
class GlideSpeed {                       // the speed of a scroll's last moments
public:
    void add(const QPointF &delta, qint64 ms);
    QPointF at(qint64 ms) const;         // px/s over the last 100 ms; zero if the last move is older than 80 ms or below 200 px/s
    void reset();
};
class TouchpadGlide : public QObject {   // event filter on the application, window events only
public:
    explicit TouchpadGlide(QObject *parent = nullptr);
};
```

Each component of `at()` is clamped to ±8000. On `ScrollEnd` the filter finds the visible `QQuickFlickable` items that are `moving` and contain the pointer, and after delivery (`QTimer::singleShot(0)`) calls their `flick(vx, vy)`; signs follow `pixelDelta`. A `ScrollMomentum` event in the gesture means the system glides: do nothing. A new gesture or a mouse press calls `cancelFlick` on a view this helper set going. The filter never swallows an event.

- [ ] **Step 1: Probe the real events.** A scratchpad `QWindow` that prints `phase`, `source`, `deviceType`, `pixelDelta`, `angleDelta` per wheel event. Ask the user to scroll in it with the touchpad (this needs them; ask, then wait). Expected: phased events with non-null `pixelDelta`. Ledger the output. If `source` is `MouseEventNotSynthesized` (Qt then glides itself, very briefly) or there is no `ScrollEnd`, adapt the end-of-gesture rule (e.g. a 60 ms pause) and ledger the ruling.
- [ ] **Step 2: Failing tests:** `glideSpeed` (deltas of (0,-20) every 10 ms → y ≈ -2000, within 10%); `glideNeedsMotion` (last move 120 ms ago → zero; 1 px per 20 ms → zero); `glideClamped`; `touchpadScrollGlides` (a `QQuickView` with a 10000 px `ListView`, `ApplyRange`, current index 0; send ScrollBegin, 8 updates, ScrollEnd as `QWheelEvent`s: `contentY` keeps growing 100 ms after the end, comes to rest, and stays there 500 ms later); `restingFingersDoNotGlide`; `mouseWheelUntouched` (NoScrollPhase: filter calls nothing).
- [ ] **Step 3:** Run → fails to compile. Implement.
- [ ] **Step 4:** All tests pass. Commit `feat(input): touchpad scrolling glides`.

### Task 8: README, checks and install

- [ ] **Step 1:** `README.md`, after the start command: one line: if the icon is blank after the first install, log out and back in. Commit `docs: a blank icon after the first install`.
- [ ] **Step 2:** `sh -c 'scripts/check.sh format && scripts/check.sh docs'`, `cmake --build --preset dev --target all_qmllint` (only the 10 known `id-shadows-member` warnings), `ctest --preset dev` (100%).
- [ ] **Step 3:** `./build.sh install` in the background; confirm `Installed.` and ask the user to judge the scroll feel and artwork smoothness. Tune `TouchpadGlide`'s numbers or `flickDeceleration` only from their report.
