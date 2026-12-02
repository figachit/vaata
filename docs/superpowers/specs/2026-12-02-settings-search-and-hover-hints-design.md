# Settings fixes, a frosted Search header and hover hints: design

## Intent

A group of small desktop and TV fixes the user listed after testing: the folder Remove button, a sidebar that is too
narrow, a red dot nobody understands, defaults per Settings section, a frosted header on Search, and tooltips that tell a
mouse user what a hold does.

## Goals, non-goals, anti-goals

- Goals: each item below, working with mouse, keyboard and controller.
- Non-goals: the first-run setup flow; movies in parts; the new-episode chip; tooltips for anything but holds.
- Anti-goals: a tooltip on touch or with keys; a notice that cannot be dismissed by fixing the cause.

## Constraints

- Whole pixels, `qsTr()`, compact QML, no new dependency; `DESIGN.md` and `CHANGELOG.md` in the same commits.
- Decided by the user: the key notice replaces the red dot; hover hints only for hold actions.

## Design

### Remove button, sidebar, subtitles note

- The folder Remove button is a red pill with a white icon while it has the key focus (`danger` look), as on hover; its
  width always equals its height (a circle), with a test.
- The Settings sidebar is as wide as its longest category name needs, never under 300 px, so a name never passes its
  highlight at any text size.
- The "From OpenSubtitles.com" note under Online subtitles is removed.

### Use defaults per section

- A "Use defaults" button at the right of the section title, shown only while a row of the section differs from its
  default. ▲ from the first row reaches it, ▼ returns.
- It asks first ("Reset <section> to defaults?", listing the settings that change); the 26 rows that have a default
  each know how to reset themselves (`reset`). A toast confirms.
- Rows with no default (actions, editors without one) are untouched.

### The key notice

- The red dot on the gear is removed. While the TMDB key is missing or rejected, Home shows a pill in its notices
  (top centre, like scanning and offline): "Add a TMDB key to get covers and info". A or a click opens Settings on the
  "TMDB API key" row. It is gone once the key works.
- (call) `app.openSettings(rowId)` opens Settings on the section and row that carry that id.

### Frosted Search header

- The results grid runs from the top of the page, under the header; the keyboard, field, recent searches and filters
  sit on a frosted bar (`GlassPanel`, as Home's category bar), so results show through blurred as they scroll.
- (call) The grid's first row starts just under the header, so nothing is hidden at rest.

### Hover hints

- A small dark pill under the pointer after it rests 0.8 s on: a poster ("Hold for menu"), a Home category tab ("Hold for
  sort and filter"), a season tab ("Hold for season actions"), an episode tile ("Hold for menu"). It goes when the
  pointer moves off, a button is pressed or a key is. Only while the mouse is in use (`keyInjector.mouseActive`).
- (call) A shared `HoverHint` item on Qt's `ToolTip`, so it is not clipped by the grids.
- `DESIGN.md`: tooltips name what a hold does and nothing else.

## Left to the builder

The exact look within the tokens; where each `reset` lives; the structure of `HoverHint`.

## Done when

Every item works in the installed app; tests cover the Remove button, sidebar width, defaults, the notice and the
tooltip rules; the checks pass.
