# Interactive controls: Qt Quick Controls behavior, the app's look

Date: 2026-12-01. Status: approved.

## Intent

With a mouse and keyboard on a desktop the app is hard to use. Clicking a Settings row changes the setting, Space does
nothing, some actions (removing a library folder) have no on-screen control, and screen readers get nothing. Every
control is built by hand from rectangles and click areas, so each one has its own partial set of states. The user wants
proven interactive components, with their states, keyboard handling and accessibility built in, while the app keeps
its TV look and its controller behavior.

## Goals

- The app's controls take their behavior from Qt Quick Controls' behavior layer (`QtQuick.Templates`): hover, pressed,
  checked, disabled and keyboard focus, Space, and screen-reader roles, names and values.
- The look stays as it is today, as defined in `DESIGN.md`.
- On a desktop with a mouse, every action can be reached by clicking, and nothing changes by surprise.
- Controller and keyboard navigation stays as it is today, on every screen.

## Not goals

- No new look, no Material, Fusion or other Qt style, no Kirigami.
- No change to what the settings are or how the pages are laid out, apart from the controls listed below.
- No touch gestures beyond what clicking already gives.

## Anti-goals (a failure even if it works)

- The TV or Deck experience gets worse: a slower or different D-pad path, focus landing somewhere new, lost sounds or
  hints, lost hold-to-confirm.
- Hand-made behavior is left in place beside the new controls, so states differ between screens.
- A control that a mouse user can only reach through a key.

## Constraints

- Qt 6.5 or newer for plain builds; the Flatpak and CI use 6.11. `QtQuick.Templates` and `QtQuick.Controls` are part of
  the Qt Quick Controls module, which the Flatpak runtime and CI already have (`QuickControls2` is in `check.sh`'s
  list of modules installed with every Qt). Nothing new to install.
- The controller arrives as injected keys (`GamepadSdl`: A = Return, B = Escape, X = F2, Y = F1). Qt's buttons
  activate on Space only, so Return and Enter stay handled by the app, and both must keep working.
- Existing behavior that must survive: interface sounds (`sounds.play`), on-demand hints (`app.hintsShown`,
  `keyInjector.mouseActive`), the `app.hoverAt` guard against Steam's stuck hover after a tap, `holdKeys` auto-repeat
  on the player's 30 s buttons, `HoldAction` hold-to-confirm, `isAutoRepeat` guards on A and Return.
- Whole pixels (`DESIGN.md`), `qsTr()` for user text, the compact QML style in `CLAUDE.md`.
- `DESIGN.md` "Deliberate choices" records the user's calls in the same commit as the change.

## Approaches considered

| Approach | Trade-off | Result |
| --- | --- | --- |
| Qt Quick Controls behavior (`QtQuick.Templates`) with the app's own look | Replaces hand-made behavior everywhere, keeps the look, no new dependency; a rewrite of each shared control and a recheck of every screen | **Picked** |
| Kirigami and its `FormCard` settings pages, restyled | Quickest Settings page; KDE's look and navigation fight the TV design, covers Settings only, needs Kirigami in CI | Dropped |
| Patch the hand-made components | Cheapest; keeps the half-made behavior the user rejected | Dropped |

## Decided by the user

- Keep the TV look on the desktop, with mouse-friendly controls added.
- Proper interactive components, not hand-made ones: approach 1.
- Settings row behavior with a mouse and keys, as in the table below, with the Remove button and the value arrows
  always visible (not only on hover).

### Settings rows

| Row | Mouse | Keyboard and controller |
| --- | --- | --- |
| Switch | A click on the switch flips it; a click elsewhere on the row only selects the row | Enter, Space or A flips it |
| Value | ‹ › buttons, always visible, step it | ◀ ▶ step it, as today |
| Few options (segmented) | A click on an option picks it | ◀ ▶, as today |
| Opens something (›) or runs an action | The whole row is the button, with a hand cursor | Enter, Space or A |
| Library folder | A visible Remove button on the row, with today's confirmation | X or F2, as today |

Everywhere: hover shows on every row and button; the full focus look (white pill, `fillRow`, High contrast ring) shows
when navigating by keys or controller. After a click or a touchscreen tap the clicked row or button keeps a faint
selected fill (`fillRowSelected` for rows, `fillSelected` for buttons), so ◀ ▶, A and X visibly act on it; the next
key or controller press brings the full look back. Space does what Enter does, except in the player; screen readers hear each control's name, kind and value; the hint bar's action
hints (such as "X Remove") can be clicked.

### Actions with only a key, outside Settings

While the mouse is in use, the hint bar stays visible and its action hints are clickable buttons (watched, favorite,
the ☰ menu, the Home and grid options). Right-click stays Back. No new buttons in the layouts.

### Space in the player

Space acts on the focused control, like Enter and A. It plays and pauses only when the seek bar has the focus or when
the controls are hidden (changed by the user after first choosing "always"). In the player's side panels and Go to
time, Space selects, like Enter.

## Design (builder's calls unless listed above)

### Shared controls

Each becomes a component on a `QtQuick.Templates` type, keeping its file name and public properties so screens change
little. Behavior comes from the template; `background` and `contentItem` keep today's drawing.

| Today | Becomes | Notes |
| --- | --- | --- |
| `Button.qml` | `T.Button` (or `T.AbstractButton`) | `activated` stays as the app's signal, emitted from the template's `clicked` and from Return/Enter; `checked`, `tip`, `hint`, `holdKeys`, `danger`, `primary` kept |
| Switch inside `FormRow` and `SettingRow` | new `Switch.qml` on `T.Switch` | the app's pill and knob |
| ◀ value ▶ in `FormRow` and `SettingRow` | new `Stepper.qml`: one pill, two round `Button` segments and the value | always visible in Settings; in the player panels as today |
| Segmented options in `FormRow` | new `Segmented.qml`: `T.ButtonGroup` of `T.Button`s | one click picks |
| `FormRow`, `SettingRow` rows | `T.ItemDelegate` | the row click selects; action and › rows activate on click |
| `EntryField`, `FieldAction` | `T.TextField` and `Button` | the on-screen keyboard stays as it is |
| `ConfirmDialog`, `Modal`, `TimeDialog`, `FileInfoDialog`, `CreditsDialog` | `T.Dialog` or `T.Popup` | modal, Escape closes, focus returns to what opened it |
| `HintBar` | action hints become `Button`s | direction hints stay text; shown while the mouse is in use |
| `PanelList`, `SidePanel` | `ListView` with `ItemDelegate` rows | |

Focus look: driven by `activeFocus` plus one app-wide flag, "the last input was a key" (from `keyInjector`, set by any
key press, cleared by a click or tap), not by the template's `visualFocus`: the app moves focus with
`forceActiveFocus()` in about 170 places, which Qt does not count as keyboard focus. A click still moves focus, so the
controller continues from the clicked control.

Accessibility: each control sets `Accessible.name` (its label or tip) and, where the template does not, its role and
value ("Text size, Large"). Icon-only buttons use their `tip` as the name.

### Stages

1. Shared controls and Settings: `Button`, `Switch`, `Stepper`, `Segmented`, the Settings rows, `EntryField`,
   `FieldAction`, `HintBar`, the dialogs. Because `Button` is everywhere, every screen is checked in this stage.
2. Player: `PanelList`, `SidePanel`, `SettingRow`, the controls bar (`Osd`), `VolumePopup`, `SeekBar` (`T.Slider`).
3. Browsing: `CategoryBar` (`T.TabBar`), cards and grids, `Details`, `Identify`, `FolderPicker`, `Search`,
   `OnScreenKeyboard`, `ArtworkPicker`, `HomeNotices`.

Each stage ships on its own: after it, the screens it covers have no hand-made behavior left.

Stage 1 is done (plan `docs/superpowers/plans/2026-12-01-interactive-controls-stage-1.md`). Two parts of it stay for
later stages: `EntryField` keeps its text drawn from `OnScreenKeyboard` (only its buttons and its screen-reader name
moved), and stage 3 moves it to `T.TextField` with the keyboard.

### Tests

Qt Quick Tests (`tests/qml`, module `KinazalaUnderTest`, registered in `CMakeLists.txt`) for each new or rebuilt
shared control: mouse click, Space, Return, Enter (and their auto-repeat), hover, disabled, `visualFocus` after a key
and not after a click, and `Accessible.name` and role. Settings row behavior is tested on `FormRow` with a stub row.
Controller paths on real screens are checked with `--script` runs and screenshots, as the player work was.

### Docs

`CHANGELOG.md` under `[Unreleased]`; `DESIGN.md` "Deliberate choices" gains the user's calls above, and the sections
on focus, list rows and hints are updated where the behavior changes.

### Look of the new row controls

Chosen from a preview page (https://claude.ai/artifact/Da2wWtDp4hwFBhTbgCUNfz):

- **Value arrows:** one pill holding ‹, the value and ›, matching the segmented options. Each arrow is a round
  segment: `fillSelected` on hover, white with dark icon when pressed. Tabler `chevron-left` and `chevron-right`.
- **Remove folder:** an icon button with the Tabler trash icon, named by its tip "Remove": a dim icon at rest, red
  icon on a `fillControl` disc on hover, red fill with a white icon when pressed. It replaces the help line's "Press X
  to remove". (First chosen as icon and word; changed to the icon with a tip.) `DESIGN.md` "no button inside a list row" gains this exception.

## Left to the builder

- `T.Button` or `T.AbstractButton` per control, and the exact structure inside each.
- Where shared drawing goes (for example a `RowBackground.qml`), as long as the look is unchanged.
- How the hand cursor and hover colors are applied, within today's tokens.
- The order of the screens inside each stage.

## Done when

- Stage 1: every row kind in the table behaves as listed with mouse, keyboard and controller; a library folder can be
  removed by clicking; Space works on every Settings control and dialog; a screen reader names every Settings control;
  the controller path through Settings is unchanged; the tests above pass in the `ci` preset.
- Stages 2 and 3: the same for their screens.
