# Hold hints and the mouse's hint bar: design

## Intent

Holding a button (or a long press) opens a menu on posters, tabs and episodes, but the bottom hint bar does not say so,
and a mouse user is told nothing. The user wants hold actions on the bar, and, with the mouse, the same bar showing what
the hovered item does. The tooltip built before for this (`HoverHint`) is not what they meant and goes.

## Goals, non-goals, anti-goals

- Goals: hold entries on the bar for keys and controller; a mouse bar for items that have a hold action; no tooltip.
- Non-goals: hints for every mouse control; a mouse icon (text pills first, an icon later); new hold actions.
- Anti-goal: a bar that shows for the mouse over ordinary buttons or while a key is used.

## Constraints

- Whole pixels, `qsTr()`, compact QML; `DESIGN.md` Deliberate choices and `CHANGELOG.md` in the same commits.
- Decided by the user: the same bottom bar; text pills; only for items with a hold action.

## Design

### Hold entries

- A hint may have `hold: true`. `HintBar` draws a dim "Hold" before its glyph (`Hold (A) More options`, `Hold Enter More
  options`). Its key sends the same key as without `hold` (it is only a label).
- Added to the pages' bars: Home (featured row and grid: `Hold A: More options`; category tabs: `Hold A: Sort and filter`
  replacing the long A label), a show's page (season tabs: `Hold A: Season actions`; episodes: `Hold A: More options`),
  Search results (`Hold A: More options`). The ☰ and X entries stay.

### The mouse's bar

- `HoldMouseArea` gets `clickText` and `holdText`. While the pointer is over it and the mouse is in use it sets
  `app.mouseHints` to `[{ btn: "click", text: clickText }, { btn: "hold", text: holdText }, { btn: "right", text: qsTr("Back") }]`,
  and clears it on leaving (only if it is still its own).
- `HintBar`, while the mouse is in use and `app.mouseHints` is not empty, shows those instead of the page's hints, and
  nothing else with the mouse. Pills read "Click", "Hold click", "Right-click" in the keyboard pill's look.
- Each item says its own words: poster "Open"; category tab "Show"; season tab "Show"; episode "Play".

### Removal

- `HoverHint.qml`, its tests, its uses in `CoverGrid`, `ImmersiveRow`, `CategoryBar` and `Details`, the module entries
  and the stub signal. `DESIGN.md`: the two lines about hover hints and keys-only hints become one rule: key hints for keys,
  controller and remote; the mouse gets the bar only over an item with a hold action.

## Left to the builder

How `HintBar` draws the "Hold" label and the pills within the tokens; where `app.mouseHints` is declared.

## Done when

A hold hint shows on each page above with keys; hovering a poster, tab or episode shows the mouse bar and leaving or a key
press takes it away; no tooltip remains; the tests and checks pass; the app is reinstalled.
