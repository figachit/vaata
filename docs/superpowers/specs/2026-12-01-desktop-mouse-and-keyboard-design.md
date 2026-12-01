# Desktop mouse, touchpad and keyboard fixes: design

## Intent

On a desktop with a mouse, touchpad and keyboard the app should feel as natural as it does with a controller on the
Deck. Six problems the user reported after testing the installed app.

## Goals

1. A library folder can be removed with arrow keys or a D-pad, not only X or F2.
2. The artwork screen moves smoothly while previews load.
3. Using the mouse on the artwork screen never makes a row jump.
4. Touchpad scrolling glides and slows to a stop, on every view that scrolls.
5. Button hints show for keyboard, controller and TV remote only, never for the mouse.
6. The desktop shows the app's icon.

## Non-goals and anti-goals

- No change to how the controller or touchscreen work on the Deck, except what is listed here.
- No new mouse-only buttons beyond "Use default".
- Not a failure to accept: a screen that glides twice (the helper's glide on top of the system's), or a selection that
  jumps back after a glide.

## Constraints

- Qt 6.5 or newer for plain builds, 6.11 in the Flatpak and CI. No new dependency.
- Whole pixels, `qsTr()` for user text, the compact QML style, decisions recorded in `DESIGN.md`.

## Decided by the user

- Hints: none for the mouse, nothing in their place.
- Holding a season tab opens a dialog with that season's actions.
- "Use default" is a visible button on the artwork screen, shown only if there is a default to go back to.
- Removing a folder: ◀ past the first folder type moves to the trash button.
- Touchpad is how they scroll; it should have inertia.

## Approaches (scrolling)

| Approach | Trade-off | Result |
| --- | --- | --- |
| One C++ helper for the whole app: reads touchpad speed when the fingers lift and flicks the view under the pointer | Same feel everywhere, covers new views; must not fight views that keep the selection in sight | **Picked** |
| A QML add-on on each scrolling view | Stays in QML; about a dozen places, easy to miss one, and QML may not say when the fingers lift | Dropped |
| Qt's settings | Almost no code; the deceleration setting affects mouse wheels only | Dropped |

Cause, from Qt 6.11's `QQuickFlickable::wheelEvent` source: touchpad frames with pixel deltas are dragged, and
`ScrollEnd` returns without starting a flick. Only wheel (angle delta) events get a glide.

## Design

Points marked (call) were not discussed; they are the builder's proposals.

### Removing a folder

- On a folder row, ◀ on the first type focuses the row's trash button; ▶ goes back to the types; ◀ again goes to the
  categories. A, Enter or Space on the trash opens today's confirmation. X and F2 still remove.
- (call) ▲ ▼ leave the trash and move between rows as usual. The focused trash is drawn as other focused buttons are,
  and the hint bar says "A Remove".

### Artwork screen speed

- Previews are already small (`w185` covers, `w300` backdrops). Measure before changing anything: frame times while
  previews arrive, with enough titles to fill both rows. Candidates to check: the placeholder shimmer animates for as
  long as the page is open, each tile draws a mask effect, previews are saved on the UI thread, and every tile hears
  every "preview ready".
- (call) Done when moving along a row during loading has no stall the eye can see, and an idle loaded page stops
  animating. Report the numbers before and after.

### Artwork mouse jumps

- Reproduce first. The suspect is the row's "keep the current tile in view" scrolling, triggered by a click.
- (call) A click, hover or touchpad scroll never moves a row on its own. Keys and the controller still keep the selected
  image in view.

### Use default

- A button at the top right of the artwork screen, shown when the cover or backdrop was picked by hand (including
  "None"). It does what X does (both go back to the default). Reached with ▲ from the covers row.
- (call) The hint bar keeps "X Use default" only while the button shows.

### Season actions

- Press and hold a season tab (mouse, touch, A, Enter or Space), or ☰ on it: a dialog titled with the season, with
  "Mark season watched" or "Mark season unwatched", and "Cancel". A short press does what it does now. X still toggles.
- (call) No dialog on the Favorites tab, which is not a season.

### Hints

- The hint bar and button glyphs are hidden while the mouse or touchpad is in use. With keys, controller or remote they
  behave as before the clickable bar: shown when presses keep doing nothing (call: that rule stays; they do not show on
  the first key press).
- Hint items are no longer buttons.

### Touchpad inertia

- One helper in `src/input`, watching the window's wheel events. It keeps the speed of the last moments of a touchpad
  scroll and, when the fingers lift, flicks the view under the pointer that can still move that way.
- It does nothing if the system sends its own glide, for mouse wheels, or below a small speed. A new scroll or a click
  stops the glide (the click opens nothing). Resting a finger does not: Qt does not report it.
- Views that don't scroll today stay that way. (call) The speed and slowing are tuned by trying them on this laptop; the
  user judges the feel.

### Icon

- Cause: the desktop started before Flatpak's icon folder existed. Restarting the desktop fixed it. No app change; the
  README says to log out and in if the icon is blank after a first install.

## Left to the builder

- The structure of the helper and its tests, and where shared drawing goes.
- Order of the work.

## Done when

- Each goal above is true in the installed app, with automated tests for the folder row, the season dialog, the "Use
  default" button, hint visibility and the glide's speed rule.
- `DESIGN.md` (decisions and the hint and focus sections) and `CHANGELOG.md` are updated.
- Scroll feel and artwork smoothness are confirmed by the user on this laptop.
