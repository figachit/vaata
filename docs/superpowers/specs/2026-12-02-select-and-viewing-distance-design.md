# Pop-out select, viewing distance and interface size: design

## Intent

Settings with named choices (several options, not on/off) look and work differently from each other today: options side by
side, a ‹ value › pill, or a plain value. The user wants one common pop-out select, as in other interfaces. They also want
the TV or handheld guess replaced by two plain settings: how far you sit (Viewing distance) and how big the interface is.

## Goals, non-goals, anti-goals

- Goals: one `Select` control for every named choice in Settings, usable with mouse, keyboard, touch and controller, and
  readable by a screen reader; Viewing distance and Interface size replace Display and Text size.
- Non-goals: the player's panels (a later stage of the controls work); the first-run setup flow (next); changing numeric
  settings (subtitle size, line height, position keep ‹ value ›).
- Anti-goal: a modal dialog for a choice; a controller user who cannot open, move in, pick from or close the list.

## Constraints

- Qt 6.5 or newer, `QtQuick.Templates` only (no new dependency). Whole pixels, `qsTr()`, compact QML.
- The row keeps the focus while the pill is closed (as for the other row controls); `FormList` owns the keys.
- `DESIGN.md` Deliberate choices and `CHANGELOG.md` change in the same commits.
- Decided by the user: a pop-out, not a modal; only on/off stays a switch; use interface size plus viewing distance; Auto
  for distance now.

## Approaches

| Approach | Trade-off | Result |
| --- | --- | --- |
| `T.ComboBox` with our own look and a `T.Popup` list | Screen-reader role, model and current index for free; popup opened by our code | **Picked** |
| Own pill and popup on `T.Popup` | Full control; no combo box role, more code | Dropped |
| `Menu` | Menu semantics, wrong for a current value | Dropped |
| The existing choice dialog | A modal, which the user rejected | Dropped |

## Design

### Select

- A pill (value and a chevron, like the old ‹ value › pill) at the row's right edge. A click, or A, Enter or Space on the
  row, opens a list under it (above when there is no room), as wide as its widest option and at most six rows tall, then it
  scrolls. The current option is marked and starts focused.
- ▲ ▼ move, A, Enter or Space or a click picks and closes, B, Escape or a click outside closes. Focus returns to the row.
  ◀ ▶ on the closed row do nothing to it (changed by the user after first choosing stepping): it has to be opened first.
- Not modal: nothing dims. While open it takes the keys (a key it does not use is dropped, not passed to the page).
- Rows give `options()` (labels), `choose(i)`, `value()`; an optional `optionColors()` puts a colour dot before each
  label (accent colour). Rows without `options` keep ‹ value ›.
- Rows that become selects: folder type, subtitle font, volume button, interface size, viewing distance, TV safe area,
  covers per row, info language, accent colour. `Segmented` is removed.

### Viewing distance and interface size

- Setting `ui/display` now holds `auto`, `close`, `desk` or `couch`. Saved `handheld` becomes `close` and `tv` becomes
  `couch`, once, on start.
- Auto is `close` or `couch` from the screen check (`DisplayInfo`), never `desk`.

| | Close | Desk | Couch |
| --- | --- | --- | --- |
| Interface size, Auto | Default | Default | Large |
| TV safe area, Auto | off | off | on |
| Volume button, Auto | shown | shown | hidden |
| Row spacing | compact | by screen size | by screen size |

- `Main.qml` computes `distance` (the setting, or the screen check), and the four lines above follow it.
- "Display" becomes "Viewing distance" (Auto, Close, Desk, Couch); "Text size" becomes "Interface size" (same values and
  setting). About's "Using" line says the distance.

## Left to the builder

The pop-out's size, spacing and motion within today's tokens; the structure of `Select` and its tests.

## Done when

Every named choice in Settings is a Select that works with each input and a screen reader; the distance table holds; the
tests and checks pass; the installed app shows both.
