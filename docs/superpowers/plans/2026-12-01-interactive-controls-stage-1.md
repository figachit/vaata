# Interactive Controls, Stage 1 (Shared Controls and Settings) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The shared controls and the Settings page take their behavior from Qt Quick Controls' templates (states,
Space, screen-reader roles) while keeping the app's look, and Settings works fully with a mouse.

**Architecture:** Each shared control is rebuilt on a `QtQuick.Templates` type (`import QtQuick.Templates as T`),
keeping its file name and public API, with today's drawing as its `background` / `contentItem`. One app-wide flag,
`keyInjector.mouseActive` (true after a mouse move, click or touch; false after any key or controller press), decides
between the full focus look and the faint after-click look. New small controls: `Switch`, `Stepper`, `Segmented`.

**Tech Stack:** Qt 6.11 Qt Quick, `QtQuick.Templates`, Qt Quick Test (`tests/tst_qml.cpp`, `tests/qml`), CMake.

**Spec:** `docs/superpowers/specs/2026-12-01-interactive-controls-design.md`

## Global Constraints

- The look stays as `DESIGN.md` defines it, except the two new row controls the user chose: value arrows as one pill
  (‹ value ›) and a Remove icon button (trash, with the tip "Remove").
- Full focus look only while `!keyInjector.mouseActive`; after a click or tap the focused control shows a faint fill:
  `Theme.fillRowSelected` on rows, `Theme.fillSelected` on buttons. The next key brings the full look back.
- Return and Enter stay handled by the app (Qt's buttons activate on Space only). Space does what Return does, except
  in the player, where Space always plays and pauses.
- Keep: `sounds.play` cues, `hint` glyphs and `app.hintsShown`, the `app.hoverAt()` guard on every hover (Steam's
  stuck hover after a tap), `holdKeys`, `HoldAction`, `isAutoRepeat` guards on A and Return.
- Right-click stays Back. Controller paths on every screen stay as they are.
- Every control has an `Accessible.name`: its text, else its `tip`, else a new `accessibleName` property.
- User text through `qsTr()`; whole even pixels (`Theme.px`, `Theme.even`); compact QML style; no em dash, no
  marketing words (the docs lint scans every file).
- New QML files go in `qt_add_qml_module` in `CMakeLists.txt`; `scripts/check.sh qml` shows no new warnings (today: 10).
- Branch `dev/improvements`; never commit `.claude/settings.json`; no push without being asked. Commit with
  `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com commit`.
- `DESIGN.md` "Deliberate choices" and `CHANGELOG.md` `[Unreleased]` change in the same commit as the behavior.

## Review Focus

1. Deck touchscreen: a tap on a Settings row, then the D-pad: faint fill, then full highlight on that same row
   (Task 4, `tapThenKeyBringsFullLook`).
2. Held Space or Return on a button that opens a dialog must not press the dialog's first button (Task 6,
   `heldSpaceDoesNotPressTheDialog`).
3. Typing a space with a real keyboard in the Settings text editor (TMDB key, languages) adds a space and activates
   nothing (Task 6, step 4).
4. An icon-only button with no `tip` has an empty screen-reader name (Task 1, step 5).
5. Qt's own `hovered` stays true after a tap on the Deck; every hover look must still go through `app.hoverAt()`
   (Task 1, `hoverFollowsTheRealPointer`).

---

### Task 1: Button on the Templates, and the QML test harness for controls

**Files:**
- Modify: `qml/Button.qml`, `tests/tst_qml.cpp`, `tests/qml/qmldir`, `CMakeLists.txt` (the `configure_file` copies)
- Create: `tests/qml/tst_button.qml`

**Interfaces:**
- Produces: `Button` (`T.AbstractButton`) with the same properties and signals as today (`text`, `icon`, `primary`,
  `danger`, `checked`, `tip`, `hint`, `selected`, `holdKeys`, `activated()`, `keyHeld(bool)`, `keyReleased()`, ...) plus:
  `property string accessibleName`, `property bool spaceActivates: true`, `signal spacePassed()`,
  `property bool quietDanger: false` (neutral at rest, red text on hover, red fill while pressed),
  `readonly property bool keyLit` (full focus look: `activeFocus && !keyInjector.mouseActive || selected`).
- Test stubs in `tst_qml.cpp`: `app` gains `hintsShown` (bool), `pointerShown` (bool), `Q_INVOKABLE bool
  hoverAt(QObject*)` returning a settable `hoverAll`; new `keyInjector` stub with writable `mouseActive`,
  `inputMode` ("keyboard"), `Q_INVOKABLE void tap(int key)` recording into `tapped` (QVariantList), `noteMouse()`;
  new `gamepad` stub with `style` ("deck"). Add whatever else `Icon`, `IconData` and `ButtonGlyph` read; a missing
  one shows as a ReferenceError in the test output.
- `KinazalaUnderTest` gains copies of `Icon.qml`, `IconData.qml` (singleton), `ButtonGlyph.qml`, `Button.qml`.

- [ ] **Step 0: Baseline.** Before any change, build `dev` and take `--script` screenshots into the scratchpad of:
  Settings (each category, a focused switch row, a focused value row), Home with hints shown, a title page, the player
  controls, a confirm dialog (remove a folder), the TMDB key editor. Same scripts again at the end of Task 7.
- [ ] **Step 1: Write the failing tests** in `tst_button.qml` (a `TestCase` with a `Button { text: "Play" }`, a
  `SignalSpy` on `activated`):

| Test | Does | Expects |
| --- | --- | --- |
| `clickActivates` | `mouseClick` | `activated` once, button has `activeFocus` |
| `returnEnterSpaceActivate` | `keyClick` Return, Enter, Space each | 3 activations |
| `repeatsDoNot` | `keyPress(Qt.Key_Return)` then an auto-repeat press via `keyPress(..., Qt.NoModifier, -1)` repeated; Space held | 1 activation each |
| `spaceCanPass` | `spaceActivates: false`, Space | `spacePassed` once, `activated` 0 |
| `holdKeysReportPressAndRelease` | `holdKeys: true`, Return press, repeat, release | `keyHeld` false then true, `keyReleased` once, `activated` 0 |
| `focusLookFollowsInput` | focus by key with `keyInjector.mouseActive = false`; then `true` | `keyLit` true, then false |
| `hoverFollowsTheRealPointer` | `app.hoverAll = false`, `mouseMove` over the button | the button's `hovered` look property false; `true` → true |
| `accessibleName` | `text: "Play"`; icon-only with `tip: "Search"`; icon-only with `accessibleName: "Close"` | `Accessible.name` "Play", "Search", "Close"; role `Accessible.Button` |
| `disabledDoesNothing` | `enabled: false`, click, Space | `activated` 0 |

- [ ] **Step 2: Run** `cmake --build --preset dev && ctest --preset dev -R tst_qml --output-on-failure`.
  Expected: FAIL (`keyLit`, `spacePassed` and `accessibleName` missing; Space does nothing).
- [ ] **Step 3: Implement** `Button` on `T.AbstractButton`: `focusPolicy: Qt.StrongFocus`; the drawn pill becomes
  `background`, the row of glyph, icon and label `contentItem`; the template's `clicked` emits `activated` (and gives
  focus, as today); Return and Enter stay in `Keys` handlers; Space goes through the template when `spaceActivates`,
  else `Keys.onSpacePressed` accepts it and emits `spacePassed`. Visual hover = `hovered && app.hoverAt(root)`.
  Pressed dip uses the template's `pressed`. Lit colors use `keyLit`; a focused button while `mouseActive` takes
  `Theme.fillSelected`. `quietDanger` colors as in the spec. `Accessible.name: text || tip || accessibleName`.
- [ ] **Step 4: Run** the same command. Expected: PASS, and `ctest --preset dev` all green.
- [ ] **Step 5: Names everywhere.** `grep -n 'Button {' qml/*.qml` and give every icon-only `Button` without a `tip`
  an `accessibleName` (`qsTr()`).
- [ ] **Step 6: Commit** `feat(ui): Button takes its behavior from Qt Quick Controls`.

---

### Task 2: Space keeps play and pause in the player

**Files:**
- Modify: `qml/Osd.qml`, `qml/Player.qml` (Skip intro), `qml/UpNextCard.qml`, `qml/TrailerPlayer.qml` (its `Osd`)

**Interfaces:**
- Consumes: `Button.spaceActivates`, `Button.spacePassed()` (Task 1).

- [ ] **Step 1:** In `Osd.qml` add `component OsdButton: Button { spaceActivates: false; onSpacePassed: osd.action("pause") }`
  and use it for every button in the controls bar. Skip intro and the Up next card's buttons: `spaceActivates: false`,
  `onSpacePassed` toggles pause the way `Player.keyActions` does for Space.
- [ ] **Step 2: Check by hand** with `--script` on a Framing clip: controls up, focus on Subtitles, `key Space`
  twice. Expected: paused, then playing; no panel opened. Same with focus on the framing button and on Skip intro
  (an episode with an "Intro" chapter: make one with `make-test-library.py --seconds 60` and chapters if none exists).
- [ ] **Step 3: Commit** `fix(ui): Space plays and pauses in the player while a control has focus`.

---

### Task 3: Switch, Stepper and Segmented

**Files:**
- Create: `qml/Switch.qml`, `qml/Stepper.qml`, `qml/Segmented.qml`, `tests/qml/tst_rowcontrols.qml`
- Modify: `CMakeLists.txt` (`QML_FILES`, test copies), `tests/qml/qmldir`

**Interfaces:**
- Produces:
  - `Switch` (`T.Switch`, `checkable: false`, `focusPolicy: Qt.NoFocus`): caller binds `checked` and acts on
    `clicked`. Today's pill and knob, 48x28 at `Theme.px`. `Accessible.name` from `accessibleName`.
  - `Stepper` (`Item`): `property string value`, `property string accessibleName`, `signal step(int dir)`. One pill
    (`fillControl`, height `Theme.controlH - Theme.pad(10)` like the segmented pill) holding a `‹` segment, the value
    (DemiBold, `Theme.fontBody`) and a `›` segment. Segments: `T.AbstractButton`, `focusPolicy: Qt.NoFocus`, round,
    `fillSelected` on hover (through `app.hoverAt`), `Theme.text` fill with `Theme.bg` icon while pressed, Tabler
    `chevron-left` / `chevron-right` (add `stepLeft`, `stepRight` to `IconData.qml`: `M15 6l-6 6l6 6`, `M9 6l6 6l-6 6`).
    `Accessible.role: Accessible.SpinBox`, name, `Accessible.description: value`; segments named `qsTr("Previous")`
    and `qsTr("Next")`.
  - `Segmented` (`Item`): `property var options` (strings), `property int currentIndex`, `signal chosen(int index)`.
    Today's drawing from `FormRow`; each option a `T.AbstractButton` (`checkable: false`, `checked` bound,
    `focusPolicy: Qt.NoFocus`, `Accessible.role: Accessible.RadioButton`), hover through `app.hoverAt`.

- [ ] **Step 1: Write the failing tests** in `tst_rowcontrols.qml`:

| Test | Expects |
| --- | --- |
| `switchClickDoesNotFlipItself` | `checked: false`, click: `clicked` once, `checked` still false until the binding changes |
| `switchTakesNoFocus` | after a click, `activeFocus` false |
| `stepperSegments` | click left segment: `step(-1)`; right: `step(1)`; pressing shows the pressed fill |
| `stepperAccessible` | role SpinBox, name "Text size", description "Large"; segments named "Previous", "Next" |
| `segmentedChooses` | click option 2: `chosen(2)` once; `currentIndex` unchanged until bound |
| `segmentedAccessible` | each option role RadioButton, the current one `checked` |
| `hoverNeedsTheRealPointer` | `app.hoverAll = false`: no hover fill on any segment |

- [ ] **Step 2: Run** `cmake --preset dev && cmake --build --preset dev && ctest --preset dev -R tst_qml --output-on-failure`.
  Expected: FAIL, the types do not exist.
- [ ] **Step 3: Implement** the three files to the interfaces above.
- [ ] **Step 4: Run** the same. Expected: PASS.
- [ ] **Step 5: Commit** `feat(ui): Switch, Stepper and Segmented controls on Qt Quick Controls`.

---

### Task 4: Settings rows

**Files:**
- Modify: `qml/FormRow.qml`, `qml/Settings.qml`
- Create: `tests/qml/tst_formrow.qml`; copy `FormRow.qml` into the test module

**Interfaces:**
- Consumes: `Switch`, `Stepper`, `Segmented` (Task 3); `Button.quietDanger` (Task 1).
- Produces: `FormRow` on `T.ItemDelegate` with the same `selected()` / `activated()` signals and `modelData` shape
  (`toggle`, `adjustable`, `adjust`, `options`, `choose`, `action`, `remove`, `value`, `detail`, `status`, `button`).
  New: `readonly property bool keyFocus` (`cur && !keyInjector.mouseActive`).

Mouse rules (from the spec): a click on a switch, value or options row only selects it; the `Switch`, the `Stepper`
segments and the `Segmented` options act. A row that is a plain action or opens something (`isButton`, or `action`
with no `toggle` and no `adjustable`) activates on click and shows `Qt.PointingHandCursor`; other rows show the arrow
cursor. A row with `remove` shows an icon button `Button { icon.name: "trash"; tip: qsTr("Remove"); tipDelay: 0; flat: true;
quietDanger: true; focusPolicy: Qt.NoFocus }` (a dim icon at rest under `quietDanger` with no text) before its control, which calls `r.remove()` (add Tabler `trash` to `IconData.qml`:
`M4 7l16 0 M10 11l0 6 M14 11l0 6 M5 7l1 12a2 2 0 0 0 2 2h8a2 2 0 0 0 2 -2l1 -12 M9 7v-3a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v3`).
Fill: `keyFocus` → `fillRow` (and ring); `cur` with mouse → `fillRowSelected`; hover (`app.hoverAt`) → `fillRowHover`.
Arrows show always on Settings rows. Accessible: role `Accessible.ListItem`, name the label, description the help
text; the inner control carries its own role and value.

- [ ] **Step 1: Write the failing tests** in `tst_formrow.qml` (a `ListView` with one `FormRow` delegate per stub row,
  each stub recording calls):

| Test | Expects |
| --- | --- |
| `clickOnSwitchRowOnlySelects` | click on the label: `selected` 1, `action` not called |
| `clickOnSwitchFlips` | click on the `Switch`: `action` called once |
| `clickOnValueRowOnlySelects` | click on the label: `adjust` not called |
| `stepperSteps` | click ›: `adjust(1)`; ‹: `adjust(-1)` |
| `segmentPicks` | click option 1: `choose(1)` |
| `actionRowActivates` | row with only `action`: click on label calls `action` |
| `removeButtonRemoves` | row with `remove`: the Remove button is visible, click calls `remove` once and not `adjust` |
| `noRemoveWithoutRemove` | row without `remove`: no Remove button |
| `tapThenKeyBringsFullLook` | click a row with `mouseActive = true`: `fillRowSelected`; set `mouseActive = false`: `keyFocus` true, `fillRow` |
| `rowAccessible` | role ListItem, name the label, description the help text |

- [ ] **Step 2: Run** `ctest --preset dev -R tst_qml --output-on-failure`. Expected: FAIL.
- [ ] **Step 3: Implement** `FormRow` to the rules above, using the Task 3 controls in place of the drawn switch,
  segments and ◀ ▶.
- [ ] **Step 4: Settings.qml.** `rowList` handles `Keys.onSpacePressed` like Return (not on auto-repeat). The folder
  row's detail becomes `root.path` (no "Press X to remove"). X and F2 keep removing.
- [ ] **Step 5: Run** `ctest --preset dev`. Expected: all PASS. Then `--script` through every Settings category with
  the D-pad and compare with the Step 0 baseline: same path, same look while using keys.
- [ ] **Step 6: Docs.** `DESIGN.md`: Settings rows section (mouse rules, arrows pill, Remove button), focus section
  (faint after click), "Deliberate choices": the user's calls from the spec, and "no button inside a list row" gains
  the Remove exception. `CHANGELOG.md` `[Unreleased]`: Settings works with a mouse (switches flip on their own click,
  ‹ › and option buttons, a Remove button on folders), Space acts like Enter, screen readers name every control.
- [ ] **Step 7: Commit** `feat(ui): Settings rows work with a mouse and Space`.

---

### Task 5: Hint bar

**Files:**
- Modify: `qml/HintBar.qml`; Create: `tests/qml/tst_hintbar.qml`; copy `HintBar.qml` into the test module

**Interfaces:**
- Produces: `HintBar` whose action hints are `T.AbstractButton`s (`focusPolicy: Qt.NoFocus`, `Accessible.name` the
  hint text) and whose `shown` is `always || app.hintsShown || keyInjector.mouseActive`.

- [ ] **Step 1: Write the failing tests:** `shownWhileMouseActive` (all flags false: hidden; `mouseActive` true:
  shown); `clickTapsTheKey` (click "X Remove": `keyInjector.tapped` is `[Qt.Key_F2]`); `directionHintsAreNotButtons`
  (a "◀▶" hint has no button role); `hintAccessible` (name "Remove").
- [ ] **Step 2: Run** `ctest --preset dev -R tst_qml --output-on-failure`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the same. Expected: PASS. Check by hand: with the mouse, Home, a title page and the grid show
  their hints and each click does what the key does.
- [ ] **Step 5: Docs** (`DESIGN.md` hints section; CHANGELOG line). **Commit** `feat(ui): hints show and click while
  the mouse is in use`.

---

### Task 6: Dialogs and the text field's buttons

**Files:**
- Modify: `qml/Modal.qml`, `qml/FieldAction.qml`, `qml/EntryField.qml`, `qml/ConfirmDialog.qml` (only if needed)
- Create: `tests/qml/tst_modal.qml`; copy `Modal.qml` into the test module

**Interfaces:**
- Produces: `Modal` on `T.Popup` with the same API (`shown`, `backdrop`, `cardWidth`, `cardHeight`, `inset`,
  `section`, `content`, `card`, `dismissed()`): `parent: T.Overlay.overlay`, fills it, `modal: true`, `dim: false`
  (the backdrop stays its own item, its click still emits `dismissed`), `closePolicy: T.Popup.NoAutoClose` (B and
  Escape stay with each dialog), `focus: true`, opened and closed from `shown`, same fade and card scale.
  `Accessible.role: Accessible.Dialog`, `Accessible.name`: a new `title` property each dialog sets.
  `FieldAction` on `T.AbstractButton` (same API, `Accessible.name: label`). `EntryField` gets
  `Accessible.role: Accessible.EditableText`, name `placeholder`, `Accessible.description` the text (not when
  `secret`). The field stays fed by `OnScreenKeyboard`: moving it to `T.TextField` belongs to stage 3 with the
  keyboard.

- [ ] **Step 1: Write the failing tests:** `opensAndTakesFocus`, `backdropClickDismisses`, `cardClickDoesNot`,
  `escapeLeftToTheDialog` (Escape with no handler: still shown), `dialogAccessible` (role Dialog, name the title),
  `heldSpaceDoesNotPressTheDialog` (a `Button` whose `activated` opens a `Modal` holding a `Button`: Space press,
  auto-repeat presses, release; the inner button's `activated` count is 0).
- [ ] **Step 2: Run** `ctest --preset dev -R tst_qml --output-on-failure`. Expected: FAIL.
- [ ] **Step 3: Implement**, then set `title` in `ConfirmDialog`, `CreditsDialog`, `GridOptions`, `FileInfoDialog`,
  `TimeDialog` and the Settings editor.
- [ ] **Step 4: Check by hand** each of those dialogs with the controller, keyboard and mouse: opens, focus inside,
  B and the backdrop close it, focus returns to the item that opened it. In the TMDB key editor, typing `a b` with a
  real keyboard gives "a b".
- [ ] **Step 5: Run** `ctest --preset dev`. Expected: PASS. **Commit** `feat(ui): dialogs on Qt Quick Controls`.

---

### Task 7: Whole-stage check

- [ ] **Step 1:** Repeat the Step 0 screenshot scripts. Expected: with keys, every screen looks and moves as in the
  baseline, apart from the Settings arrows pill and Remove button.
- [ ] **Step 2:** `cmake --preset ci && cmake --build --preset ci && ctest --preset ci`, then
  `BUILD=build/ci scripts/check.sh`. Expected: tests pass, no new qmllint warnings, no tidy or clazy findings in
  changed lines, docs and format pass.
- [ ] **Step 3:** Mark the spec's stage 1 done (a line under "Stages"). **Commit** `docs: interactive controls stage 1 done`.
