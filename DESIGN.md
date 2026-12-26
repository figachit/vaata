# Design

Values live in `qml/Theme.qml`. This file gives the roles and rules behind them. Update both together.

## The idea

Made for a couch and a controller: large type, one clear focus, and a dark frame so the artwork carries the colour.
The interface stays neutral around it, with one accent the user chooses.

- **Browsing** (Home, title page, artwork): the art leads. Backdrops fill the screen, covers are the content.
- **Operating** (Settings, side panels, dialogs, player controls): scanability and clear focus come first.

Reference points: Steam's Big Picture and Steam Deck library (glass bars, pill tabs, controller hints). Not a copy.

## Priorities

In this order. When two clash, the higher one wins.

1. **Responsive.** Every press answers at once: within one frame for focus and selection, within 100 ms for
   anything else. When the real work takes longer (a server, a scan, a decode), show the result it will most likely
   have (optimistic: mark watched, favorite, delete), and only when that can't be known, a loading indicator. Never a
   half-ready screen: no empty box while a picture loads, no text that jumps in later, no layout that moves. The only
   in-between states are the loading indicators (the breathing logo, the magnifier, the cover shimmer). Prepare
   ahead what the user is likely to reach next (the next pictures, the next page), so it is ready when they get there.
2. **Smooth.** No hitch the user can see. Every frame on time at the screen's rate (60 Hz on the Deck LCD, 90 on the
   OLED, so 16 ms or 11 ms a frame). Slow work (files, the database over many rows, decoding pictures, parsing) runs
   off the UI thread and hands its result back; the UI thread only applies it. Network calls already don't block.
   Big jobs go in small pieces, and wait while a film plays.
3. **Light.** Carry only what the app needs: few dependencies, small memory, little disk, no work nobody sees.
   Preparing ahead (priority 1) stays bounded: the next few items, not the whole library. Every new feature states
   its cost to run (CPU, memory, network, battery), to build and to maintain, and is weighed against what it gives.

## Character

Calm and confident, like a good home cinema. The app knows what you watched, what's next and when you'll finish.

- **Proportional.** Daily actions (opening, favoriting, marking watched) get quiet, certain feedback. Rare moments
  (a season or show finished, the first scan, a drive coming back) may say a little more.
- **Never in the way.** No sound over a playing film. Nothing blocks or delays, and everything can be dismissed
  at once. It must still feel right the hundredth time.
- **Truthful.** Wording never claims more than the app knows.
- **Own materials.** The show's logo and backdrop, the dot screen, the accent, short plain sentences. No whimsy, no
  exclamation marks.

## Sizing

Designed for the Steam Deck (1280×800, 7"), scaled by `Theme.px()` for TVs (type and space have their own rules, see
Typography). Check every change fullscreen at
1280×800. A desktop window (1280×722) hides problems.

## Whole pixels

Every size, offset, border and gap that rests on screen is a whole number of pixels, at every screen size and text
size. Scaling for a big screen or a larger text size multiplies values, and a product such as 13 × 1.5 = 19.5 puts an
edge between two pixels: it blurs, leaves a seam, or moves centred text by half a pixel. So:

- **Scaled values are rounded where they are made.** `px()` and `fs()` round to whole pixels. `pad()`, `gap()`,
  `space()` and `Theme.even()` round to whole **even** pixels, so half of them (centring, half a width, a radius of
  height / 2) is whole too. A new size or space goes through one of these, never a bare `value * scale`.
- **Source values sit on the 2 px grid** (2, 4, 6, 8, 10, 12, 14, 16, 20 …): never 3, 9 or 0.5.
- **A value computed on screen is rounded.** Centring (`(width - w) / 2`), halves and ratios are wrapped in
  `Math.round` or `Theme.even`. A bare division in a size or position is a bug.
- **Sizes that follow text come from rounded theme values** (`controlH`, `lineBody`, `chipH`, `Theme.fs()`), not from
  `implicitHeight * 1.2`.
- **Nothing that rests on screen is scaled by a ratio.** A focused or selected item grows by whole pixels with
  `PixelScale`, not `scale: 1.05`. Brief press and enter scales (0.97, 0.96) that end at 1 are fine.
- **Text is centred on its cap height** with `CapText`, which rounds its own offset.
- Video, artwork and the blurred glass bars are scaled by their own rendering and are exempt.

Check at 1280×800 and at a TV size with larger text (1080p and 4K at Couch, and at Largest), looking at edges: no soft borders, no
1 px seams, no text a pixel off centre.

## Colour

### Strategy

A near-black canvas, three text levels, one accent. The accent marks what you act on and where things stand:
actions, progress, selection, the rating. If everything is accent, nothing is. No tints taken from artwork, no
extra brand colours.

**High contrast** (Settings, Appearance): `textFaint`, `textDim` and `textSoft` each step up one level, `hairline` and
the focus ring get stronger, the dialog `scrim` and every `Scrim` over art get darker. Tokens change, so screens need no
code of their own.

### Roles

| Token | Value | Role |
|---|---|---|
| `bg` | `#0B0D11` | Canvas |
| `surface` | `#161A21` | Panels, dialogs, empty tiles |
| `surfaceHi` | `#222833` | Raised surfaces, toasts |
| `text` | `#F2F4F7` | Primary text, values, the details line |
| `textDim` | `#A3ACB9` | Secondary text: descriptions, unselected tabs |
| `textFaint` | `#7E8796` | Captions, metadata, section headers |
| `accent` | user choice | Primary action, progress, selection, ★ rating |
| `accentText` | computed | Text on accent fills |
| `danger` | `#E5484D` | Red text and icons |
| `dangerFill` | `#D13438` | Filled destructive buttons (white label) |
| `good` | `#46A758` | Watched ✓, valid status |
| `scrim` | `#CC0B0D11` | Behind dialogs |

Accents (Settings → Accent colour): Amber `#F5A524` (default), Coral `#FF6B5B`, Rose `#F0609E`, Violet `#9D7BFF`,
Sky `#3BA7FF`, Mint `#2FD4A0`.

Translucent white fills, by role. Never write `Qt.rgba` in a screen:

| Token | Alpha | Role |
|---|---|---|
| `fillSubtle` | 0.08 | Quiet resting tiles, list-row hover |
| `fillControl` | 0.10 | Resting buttons, tab hover |
| `fillSelected` | 0.16 | Selected while focus is elsewhere; hover on stronger items |
| `fillStrong` | 0.24 | Button hover, focused quiet tile |
| `track` | 0.25 | Empty part of progress and volume bars |
| `trackLit` | 0.50 | The seek bar's piece for the chapter tile selected in the strip |
| `trackOnArt` | mid grey 0.6 | Empty part of progress bars over art: black vanished on dark art and white on light, this shows on both |
| `glass` | `surfaceHi` 0.78 | Notices and the hint pill over artwork (Home, top centre) |
| `hairline` | 0.12 | Thin borders on dark panels |

These names alias Material 3 roles in `Theme`, which hold the values: `surfaceContainerLowest` (bg), `…Low` (surface),
`…High` (surfaceHi), `…Highest` (a step above), `surfaceInk` and `surfaceInkVariant` (text, textDim; Material's
`onSurface`, renamed because QML reads `on` and a capital as a signal handler), `outline` (hairline), `primary` and
`primaryInk` (accent, accentText), `error` (danger).

**State layers**, as Material: hover lays the text colour over a fill at 8 %, a click's focus and a press at 10 %, a
drag at 16 % (`Theme.stateOpacity(look)`, `Theme.layered(base, ink, look)`, `Pressable.stateLayer`). Focus by keys is
not a layer: it is the white pill or the row fill, seen from the couch. The row fills for hover, a click's focus and a
press come from these layers.

### Where the accent goes

- **Yes:** the primary button (Play, Resume), progress and volume bars, the seek offset while scrubbing, "In use",
  "Now" and "Up next" labels, the unwatched-episode count, the ★ rating.
- **No:** metadata lines (`text`, with only the rating in accent: `Theme.metaLine()`), setting values, paths.

### Contrast

Checked with computed ratios: 4.5:1 for text, 3:1 for large text (≥ 18.7 px bold), icons, controls and focus rings.

| Pair | Ratio |
|---|---|
| `text` / `textDim` / `textFaint` on `bg` | 17.6 / 8.5 / 5.4 |
| `textFaint` on `surface` / `surfaceHi` | 4.8 / 4.1 (captions on raised surfaces only) |
| `accentText` (dark) on the six accents | 5.9 to 9.8 |
| White on `dangerFill` | 4.9 |
| Count on a tab's chip: `bg` on `textDim`, `bg` on `text`, `text` on `bg` | 8.5 / 17.6 / 17.6 |

- `accentText` picks dark or white, whichever contrasts more (`Theme.contrast()`). A new accent needs no case.
- A fill and a text colour are separate tokens when one value can't pass both (`danger` / `dangerFill`).
- Colour is never the only signal: badges carry text or a shape (✓, ♥, "In use"), destructive buttons a label.

## Typography

### Family and weights

Inter, embedded (`fonts/`, loaded in `main.cpp`) and set as the application font. No text item sets its own family.

- **Bold:** page titles and display text.
- **SemiBold** (`Font.DemiBold`): titles, buttons, setting values, labels, badges, tabs.
- **Regular:** body and secondary text.
- **Medium:** the application font when the text scale is 1.1 or more (Couch at Default, or a larger Interface size), so unweighted text reads
  better across a room.

No other weights. A state (focus, selected, current) never changes a text's weight: that would change its width and
shift what is next to it. State shows in colour, fill or a badge.

### Scale

Five roles. Weight, tracking and colour go with the role, so the same role looks the same on every screen.

| Token | px at 1280×800 | Role | Weight | Tracking |
|---|---|---|---|---|
| `fontCaption` | 13 | Help lines, hints, badges, timecodes, metadata, all-caps labels | Regular (SemiBold on badges and labels) | 0 (caps +1 px) |
| `fontBody` | 16 | Buttons, rows, values, descriptions, tabs, keyboard keys | Regular, SemiBold for controls and values | 0 |
| `fontTitle` | 22 | Dialog, pane and section titles | SemiBold | −2% |
| `fontPage` | 32 | Page titles (Settings, Search, Artwork, Identify) | Bold | −2% |
| `fontDisplay` | 46 | Names without a logo, big digits | Bold | −2% |

Nothing else: no one-off sizes. Glyphs and icons have their own sizes (`px()`), not type roles.

In code a text takes its role: `Label { role: "caption" }` (`display`, `page`, `title`, `body`, `caption`, and `caps`
for the SemiBold all-caps labels with +1 px), which sets the family, size, weight, tracking and colour from
`Theme.type`. Set `color` or `font.weight` on a Label only where a state changes them.

### Text size and big screens

A font size is `Theme.fs(v, share)`, never `px()` directly: `round(px(v) × textScale^share)`. Settings → Appearance →
Interface size is a step from the base the viewing distance gives (1.0, and 1.1 from the couch; see Viewing distance,
below): Smaller -0.1, Default, Larger +0.1, Largest +0.2, kept between 0.8 and 1.4. A role takes a share of the text size: caption and body all of it (share 1, read from a distance), titles
0.75, page and display 0.5 (already big).

| | Deck | 1080p, Couch | 4K, Couch |
|---|---|---|---|
| Caption | 13 | 20 | 39 |
| Body | 16 | 24 | 48 |
| Title | 22 | 32 | 64 |
| Page | 32 | 45 | 91 |
| Display | 46 | 65 | 130 |

### Space

Type establishes scale, space establishes density: space follows type, more gently, in three tiers. `growth` is
screen scale × text size (1 on the Deck at Default); a tier takes a share k of it, `1 + k × (growth − 1)`.

| Tier | k | Use |
|---|---|---|
| `pad(v)` | 0.2 | Inside a control: button, row, chip, tab, an icon's gap. Nearly static. |
| `gap(v)` | 0.6 | Between a title and its text, rows, cards, columns, the parts of a dialog. |
| `space(v)` | 1.0 | Page gutters, dialog padding (`Modal.inset`), immersive list margins. As much as the type. |

- Values are written on a **2 px grid** (2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 40, 48 …) and come out as whole,
  even pixels (Whole pixels).
- Controls get their height from text: `Theme.controlH` = a line of body text + 2 × `pad(12)` (44 px on the Deck, 58 at
  1080p at Couch). Tabs are `tabH`, notice pills `pillH`, badges and count chips `chipH`. A row is its text plus
  `pad(10)` above and below, so bigger text always gets its room.
- `px()` stays for sizes that follow only the screen: covers, icons, bars, radii, hit areas.
- One dialog pattern (`Modal`): the card padding is `inset` (`space(32)`) on all sides, the parts of its content are
  `section` (`gap(20)`) apart, titles are `fontTitle`, text is `fontBody`, buttons are `Button`. `ConfirmDialog`,
  `GridOptions`, `FileInfoDialog` and `TimeDialog` all use it.

### Rules

- Reading text is never below 13 px. 
- Descriptions run about 65 characters per line (`fontBody * 34` on the title page), `lineHeight: 1.15`.
- All-caps labels get `Theme.capsSpacing` (1 px).
- Changing or aligned numbers (times, counts) use `font.features: { "tnum": 1 }`.
- Long text ends in an ellipsis (titles, headings) or wraps to a fixed line count (descriptions). It never overflows.
- Hierarchy uses size, weight and colour together. Adjacent roles differ in more than one.

## Words

Plain, short, US English ("favorites", "color"), sentence case, no exclamation marks.

- **Buttons and menu items** say what happens, verb first, two or three words: Play, Start over, Mark watched,
  Add to favorites, Remove from library. The same action has the same words everywhere. A label ends in "…" only
  when it opens more choices (Identify…, Move to category…), never when it acts at once.
- **Toggles** name the action while off and the state while on: Mark watched → Watched. The favorite button names
  the action either way: Add to favorites / Remove from favorites. In menus and hints, the action either way:
  Mark watched / Mark unwatched. Never "Toggle".
- **Resume** names where: "Resume 29:33" for a film, "Resume S1:E2" or "Resume Part 2" in a strip. Going back
  to the start is always "Start over".
- **One word per idea:** Identify (the action) and "matched" (its result); "update your library" (not scan or
  rescan); titles in lists and counts, "video" for a file you can play; Series (not shows); drive (not disk) and
  folder (not location); "saved images", covers and backdrops (not cache or posters); sign in (not log in);
  "your library". Hide is reversible, Remove leaves the library and keeps the files, Delete removes the files, and
  each dialog says which. No developer words (metadata, scan, cache); a row that states a measurement keeps its
  technical name (Bitrate, Track). Names people may know from their TV stay, with a plain explanation
  beside them: "HDMI-CEC adapter", "your TV remote".
- **Dialogs:** the title is the question or what happened ("Remove “Gilda”?", "Couldn't play this video"). The
  confirm button repeats its verb ("Remove", "Delete permanently"). **Cancel** abandons a pending action; **Close**
  ends a panel or an error; **Back** goes up one level. No "Yes/No", no bare "OK".
- **Toasts** state the result, title in quotes: "“Gilda” removed from your library". Errors lead with what happened,
  then the likely cause and what to do. Never show a system or tool message as it is.
- **Hints** are one or two words per button (Open, More options, Back, Change) and match what the button does
  now ("Mark unwatched" on a watched episode).

## Icons

`Icon.qml` draws icons as vector paths (Qt Quick Shapes) from **Tabler Icons** (MIT, `licenses/tabler-icons.txt`):
24×24 grid, 2 px stroke, round caps and joins. Play, Pause, Next episode and the heart come from Tabler's filled
set. For a new icon, take Tabler's path data and drop the empty `M0 0h24v24H0z` frame. Only Autoplay and Stop are
our own, on the same grid and stroke. Audio is Tabler's waveform. Text marks (★, ♥ and ✓ in season tabs, ◀ ▶ on
adjustable rows) stay font glyphs.

## Sound

Interface sounds are quiet confirmations, never decoration.

- **The hint bar** shows when keys keep doing nothing, and with the mouse only over an item with a hold action. Its hints are text.
- One sound per press, the most telling one (toggle, remove over a plain move).
- Only in answer to the user. A page loading stays quiet.
- Pages, menus and dialogs have open and close sounds, which replace the click or B that caused them. In the
  player, only while paused.
- A new interaction reuses an existing cue.

## Layout

- `Theme.px(v)` scales a 1280×800 value by `min(width / 1280, height / 800)`, at least 0.6. Sizes go through it;
  spacing goes through `pad`, `gap` and `space` (Typography, Space).
- **Whole pixels only**, at every screen and text size (Whole pixels).
- `gutter` is `space(48)` on the sides of every screen (the TV safe area can make it larger). `radius` 8 px for tiles,
  panels and buttons.
- **Home grid** fills the width between the gutters. Covers stay nearest 150 px, then whole-pixel cells stretch them
  under ±8% so the columns end exactly at both gutters. Fractional cell widths drop a column.
- **Covers** are 2:3, backdrops and stills 16:9. Images decode at their shown size (`sourceSize.width` ≈ shown × 1.15 × the screen's device pixel ratio).
  TMDB posters are fetched at w342, sharp up to ~340 px.

## Surfaces and states

Corners come from `Theme.shape`: `xs` 4 (covers, a text selection), `sm` 8 (keys, small boxes; `Theme.radius`), `md` 12
(cards, rows like Checkbox), `lg` 16 (panels and dialogs), and height / 2 for a pill. A radius in pixels fails
`tests/repo/test_loose_values.py`.

### Every input

- **Three ways in, always:** controller, keyboard and mouse. A control that can be focused can also be hovered and
  clicked, and the other way round. Design each state: rest, hover (a step lighter: `fillRowHover` for rows,
  `fillStrong` for tiles and buttons; pointer cursor), focus, pressed, chosen, disabled. Hover goes through
  `app.hoverAt(item)`, never a bare `containsMouse` (a tap on the Deck leaves it stuck).
- **Whatever reacts to focus reacts to hover too**, and every new interaction is tried with the D-pad and with the mouse
  before it is done. Anything drawn for a focused control (a shade, a label that opens, a hint) follows the control's
  `look` (`focus` or `hover`), never `activeFocus` alone: the Home corner shade once showed only for the D-pad.
- **Every focusable thing can be reached with the D-pad** from every other control, both ways. When a step has
  controls above the buttons at the bottom, Up from those buttons must land on the last one, and Down must come back.
  Check by walking the screen with Up, Down, Left and Right.
- **The D-pad moves by where things are** (`FocusGroup`, after Android's FocusFinder and Flutter's directional
  traversal): a group finds the nearest control the way the key points, in line first. A group remembers its last
  control (`restore`), can name where it is entered (`entry`) and where a key leaves it (`upExit` and the others).
  Don't mix `KeyNavigation` into a group: `KeyNavigation.down: X` also sets X's Up, even while the sender is hidden.

### Focus and covers

- **Focus:** the focused item grows by about 16 px and gets a 3 px `text` ring outside the image (radius + 3).
  Outlines drawn on a square image show its corners past the rounded ones, so keep rings outside.
- **Covers, stills, thumbnails** have a 4 px radius (`coverRadius`, drawn by `RoundedImage`). Their focus ring and
  hold outline sit 3 px out at 7 px, so the curves are concentric. Every cover has a 1 px `hairline` just inside
  its edge, so dark art doesn't melt into the background.
- **Pills** (tabs, selections): focused = `text` fill with dark text; selected while focus is elsewhere =
  `fillSelected`; hover = `fillControl`.
- **List rows** (Settings rows and categories, player panel rows, pickers, Identify lists): focused = a fill
  (`fillRow`, white 14%), with no ring. The text keeps its colors, the help text steps up one level (`textFaint` to
  `textDim`) so it stays readable, and the controls in the row keep their normal look. A row that is selected while
  focus is elsewhere uses `fillRowSelected` (8%), hover `fillRowHover` (5%). The fill is about 1.5:1 on `bg`, a
  chosen exception to the 3:1 rule; High contrast adds a 2 px ring inside the edge (`ringRow`).
- **Focus after a click or tap:** the full focus look (the white pill, `fillRow`, the ring) shows while keys or the
  controller are in use (`keyInjector.mouseActive` false). After a click or a touchscreen tap the focused row keeps
  `fillRowSelected` and a focused button `fillSelected`, so what A, Space or X would act on stays visible; the next key
  brings the full look back.
- **Glass bars** (`GlassPanel`): the Home category bar and the hint strip while browsing. A blurred, tinted live
  copy of the grid (half resolution, `bg` base, tint `bg` at 62%). Margins keep the focused cover and the first
  and last rows clear of the bars.
- **Watched:** a dark layer over the art until focused. No badge.

### Focus treatments

One of these per part, so a new part reuses one instead of inventing a fourth. Android TV's focus system builds focus
from scale, outline, glow and colour; the app uses scale (in whole pixels), outline and colour, never glow.

| Part | Focused |
|---|---|
| Covers, stills, wide tiles, chapter tiles | Grow by about 16 px (whole pixels, `PixelScale`), 3 px `text` ring outside |
| List rows (Settings, panels, pickers, Identify) | `fillRow`, text unchanged (High contrast adds the `ringRow` ring) |
| Pills, tabs, buttons, keyboard keys, field buttons | `text` fill with `bg` content |
| Text field | Hover lifts half a notch, focus a whole one (`fillControl`; only while the keys are hidden), caret in the accent |
| Seek bar | Turns to the accent |

### Badges

`Badge`: one size and shape (22 px pill, 12 px semi-bold, tabular figures, 6 px from the edge), four kinds.

- **Current** (accent, dark text): the one in use.
- **New** (amber): arrived since you last looked. The word or the "+" says which kind of new.
- **Favorite:** red circle with a white ♥.
- **Neutral** (`bg` at 80%, hairline edge, white text): information.

Placement by meaning: state at the top right, the heart always in the very corner, other state to its left. Facts
at the bottom right. Progress bar along the bottom. The top left stays empty, since posters often put their own
title art there.

### Progress on a picture

`EdgeProgress`: the one bar for progress shown on an image. 6 px, flush with the picture's bottom edge, only the
bottom corners follow the picture's radius (`cornerRadius`), `trackOnArt` for the empty part and `accent` for the
filled part. Every `PosterCard` uses it (covers, featured tiles and the episode strip: how far into a film or
episode, or the episodes watched of a show under way), and so does the playing chapter's tile in the player (how far
into the chapter). Any new place that shows progress on a picture uses this component, with no bar of its own.
Progress that is not on a picture (the seek bar, volume, settings) has its own bars on `track`.

### Text entry

`EntryField` is the one place typed text shows. It spans exactly the keyboard's width, so its edges line up with the keys. The keyboard button and Clear are bare icons at rest (the keyboard's is accent while the keyboard is on); the focused one fills white and names itself, since the Deck has no hover. The focused field lifts a notch (no outline) and its caret takes the accent and blinks, 500 ms on and off (`CaretBlink`): solid while typing or moving it, steady with Reduce motion. The keys ⇧ ◀ ▶ Space ⌫ Paste carry Tabler icons at one size, 22 px, in the 2 px stroke the rest of the icons use, so their weight matches the letters; Paste has its name beside its icon. The keyboard runs A to Z, seven to a row (fewer D-pad moves than QWERTY), with digits on top.

### New titles and episodes

- **New titles** (Home grid): a soft light outline (text at 40%, 2 px, not the accent) on the focus ring's line until first focused. A soft band of light sweeps across the cover once when the grid comes into view (staggered 50 ms per tile, capped; none with Reduce motion).
- **New episodes:** an amber "+2" at the top right of a show's cover; a season tab's count chip turns amber. An episode tile shows "New" at the top right. A series under way has a progress bar along the bottom of its cover. A new film has only the outline.

### Controls and dialogs

- **Checkbox** (`Checkbox`): a row-sized pill with the box, a label and a detail at the right (a path). It never flips
  itself: the owner binds `checked` and acts on `toggled()`. Fills as Button's: rest, a click's focus and hover a step
  up each; focus is the white pill. The setup wizard's folder rows use it.
- **Menu** (`Menu`): a short list of actions under the control that opened it (above when there is no room), the look of
  Select's list. ▲ ▼ move, A picks, B closes, and the focus goes back to the opener; a danger item is red, a chosen one
  has a check.
- **Toggles** (Watched, Favorite on the title page): on = the label changes and the icon takes its colour (green ✓, red ♥); no accent ring, so amber stays for the main action.
- **Shading over art** (`Scrim`): fades from dark to clear ease in and out (smoothstep, 11 stops). A straight ramp shows a light band at its kink. Don't hand-write `GradientStop` ramps for shading.
- **Player cards** (Audio, Subtitles): a rounded card at the right, inset by the gutter, as tall as its content (at most ~70%), growing from the bottom-right button (scale 0.96 + fade). The video isn't dimmed, so changes show live.
- **Seek bar:** white, accent only while focused or hovered. While scrubbing, a pill above the knob shows the target time. With chapters the bar is one piece per chapter, cut by a 2 px gap at each chapter start, with square ends (no tick marks). A gap is left out where its piece would be under 8 px wide, so a very short chapter or very many never turn it into dust. The fill runs through the gaps. A selected chapter's piece grows by 4 px and takes `trackLit`. The volume level shows as a bar above its button while focused.
- **Subtitles** (plain text, e.g. SRT): DejaVu Sans by default, size 44 at 720 lines, 2.2 outline with a 0.25 blur and a light shadow, line spacing 3, 7% of the height above the bottom. Styled ASS subtitles keep their own fonts.
- **Empty and error states** (`EmptyState`, `Illustration`): a spot illustration (line drawing, 64-unit grid, one detail in the accent over a soft glow), a title, one sentence saying what to do (two get a line each, with an explicit break in the string), at most two actions. Errors use the same layout with the detail in red, never a red screen. Say *why* it's empty.
- **TV safe area:** text and controls keep 5% from the sides (Android TV's overscan margin, 96 px at 1080p) and 60 pt from top and bottom of a 1920×1080 picture (tvOS, scaled). `Theme.gutter`, `edgeTop`, `safeX`, `safeY` carry it. Backdrops, video and frosted bars still reach the edges. Button-hint rows stay 16 px from the edge, as on-demand help.
- **Pages without art** (Settings, Search, pickers) paint their own `bg`. A new page fades in over the old one, and the old one must not show through when the fade ends.
- **Settings row height** follows the screen (`Theme.density`): compact at Close distance (52 px, 58 with help, on the
  Deck), comfortable on a TV up to about 1080p (as 60 and 68 at Deck size), roomy above that (68 and 76). Category
  rows grow with it. Player panels and other lists keep their own height.
- **Settings rows:** the label with its help text under it, the control on the right edge, hairline dividers. On/off is always a switch (amber when on), also in the player panels; never a row whose value reads On or Off. A choice among named options (anything but on/off) is a pill with the value and a chevron that pops a list out under it (`Select`, not a modal: A, Enter, Space or a click opens it, ▲▼ move, A picks, B closes; the arrows do nothing to a closed select, it has to be opened first); a number keeps ‹ value › in one pill (`Stepper`), its arrows always shown. A value that opens an editor or page ends in ›. A setting that differs from its default says so at the end of its help line, in a dimmer tone: "… · Default: Auto". A plain action (Add folder…, Update library) is a plain row with its label, no button inside: the row's ring is the only focus cue, and while it runs its status ("Updating…") stands in for the label. With a mouse, a click on a switch, value or options row only selects it and its control acts (the switch, ‹ ›, an option); a plain action or a › row acts on a click and shows the hand cursor. A library folder has a trash icon button before its kind, with no tooltip (its screen-reader name is "Remove"): red, the same confirmation as X. Space does what A does.
- **Metadata line:** parts are separated by a dot with three spaces on each side (`Theme.metaSep`), also inside a part that has dots of its own ("2010 · 2h 28m"). The credit line under it has the label dim and the names in the text colour.
- **Descriptions** on the title page: films up to 4 lines, series always 3, so moving between a series and its episodes never shifts the page.

## Motion

Motion explains what happened and where you are. It never makes you wait. No scroll reveals, parallax or
staggered entrances.

### Timing

Every duration comes from `Theme.dur` (or `Theme.anim`), named by what the motion is for; a number in a `duration:`
fails `tests/repo/test_loose_values.py`, and so does a name Theme does not define. The values are the ones the app
already used most; a rare one went to the closest faster value.

| Token | ms | For |
|---|---|---|
| `feedback` (`Theme.anim`) | 90 | Colour or opacity on focus, hover, press |
| `exitQuick` · `exit` | 100 · 120 | Small things leaving · surfaces leaving (dialog, panel, a page's content) |
| `enterQuick` · `enter` | 150 · 180 | Small things arriving or shifting · surfaces arriving (page, dialog, player controls) |
| `change` | 200 | Part of a screen changing in place (a size, a margin, a small fade) |
| `cursor` · `cursorWide` | 120 · 200 | The highlight moving in a list of rows · over covers or chapters |
| `scroll` | 150 | A view scrolling to the focus |
| `slide` | 220 | Content swapped sideways (a tab, a season) |
| `travel` · `fade` | 250 | A bar or card sliding into place · a whole layer fading |
| `travelSlow` · `fadeSlow` | 300 | Layout moving (the grid, Home's hero) · a big layer fading (the backdrop) |
| `entrance` | 450 | A page's hero arriving (the title page) |
| `stagger` · `spin` · `pulse` | 60 · 900 · 1400 | The step between parts that arrive in turn · a spinner's turn or a shine's sweep · a placeholder's breath |

Home's backdrop and title text keep their own timeline: `Theme.beatOut`, `beatIn`, `beatSettle` (120, 300, 650).

Exits are faster than entrances. `Easing.OutCubic` for routine movement, `Theme.enterEasing` (OutQuint) for
entrances. No bounce or elastic curves.

### Patterns

- **Immersive list backdrop** (Home) changes once focus rests (180 ms), so holding the D-pad doesn't fade through every tile. The
  title text and picture change on one timeline (`Theme.beatOut` 120, `beatIn` 300, `beatSettle` 650 ms): the old
  text goes, the new picture cross-fades in at 103% and settles, and the text rises with it. Focus feedback (zoom,
  ring) is not part of it. If the picture is slow, the text waits at most 300 ms. Reduce motion: a plain cross-fade.
- **Title page entrance:** the backdrop is up already, so only the info rises 24 px while fading in (450 ms). The
  episodes follow 60 ms later. Going back is a quick fade.
- **Hold** (A, mouse, finger): the accent draws round the card on the focus ring's line, from the bottom-left up the
  left side and round. It completes when the title menu opens (550 ms). It starts after 150 ms so a tap doesn't flash
  it, and the card sinks slightly. Released early, it goes. The same ring (`HoldRing`) runs round a Home category
  tab, where a hold opens Sort & filter, and round a season tab, where it opens the season's actions.
- **Tips** on icon buttons appear after focus or the pointer rests 1.2 s. Moving away hides them at once. Tips that
  show a live value (volume) appear immediately.
- **Toggles:** badges pop in (0.6 → 1, 150 ms) and fade out (100 ms). Watched or Favorite's icon pulses once.
- **Category and season changes:** content slides out the way you went (120 / 100 ms), the new set slides in
  (220 ms). Tabs follow at once.
- **Dialogs:** the scrim fades in (180 ms), the box settles from 96% (200 ms). Closing is a 120 ms fade. Focus moves
  at once.
- **Toasts** drop 10 px from the top edge and fade out.
- **Loading and buffering:** the title's logo (or name) breathes mid-screen (opacity 1 ↔ 0.25, 1.4 s each way). It
  waits 0.6 s while a file opens and 1 s mid-playback (mpv's `seeking`, or waiting for the cache). Short stalls and
  ordinary seeks never show it. Over a stalled frame the picture dims behind it.

### Reduce motion

Settings → Reduce motion. Everything that travels (slides, pops, zooms, the title page rise) uses `Theme.move(ms)`,
which is 0 when reduced. Fades, the hold bar and the loading pulse stay, since they carry feedback. Every new
animation that moves something uses `Theme.move()`.

### Cost

Animate opacity, scale and position only. Blur stays in the glass bars (half resolution, live only while shown).
Nothing blurs or filters full-screen layers while video plays.

## Deliberate choices

Calls the maintainer made. They are decisions, not defaults: do not change one without asking. When a later call
replaces one, edit its line. Newest changes are in the commit history.

### Missing artwork

- A file never gets the dot screen while the title has some picture: no cover shows the backdrop blurred (20px blur, 20% darker, 125% zoom, 110% color), no backdrop shows the cover the same way, and the title stays on top. No hint that it is a stand-in. The aurora is left for the app's own empty state. With neither, a frame from the video is the backdrop and the cover is a blurred copy of it; a show uses its first episode's picture. A picture that fails to load falls through the same chain (the other picture, then the frame), and a frame is taken at once for a title on screen that has none. While a frame is still coming the backdrop is plain dark, never the dot screen: that stays for the app's own empty state and for files nothing can be taken from.

### Player panels

- **A file with one audio track shows only its name** in the Audio panel (no "AAC - Stereo - Default" line), like the
  stepper row of a file with several tracks. The codec and channels are in the track list, one line under each name. A long
  name was squeezing the description into a narrow, wrapped column.

### Skip intro

- **Intros and credits are found by sound** when a file has no named chapters: the episode is compared with its neighbours
  when it is played, not for the whole library after a scan, so no work goes to shows nobody watches. A named chapter
  always wins. The setting is in Experiments, on by default, until it has proven itself; then it moves to Playback.
- **The Skip intro button looks like Home's Search and Settings** (dark at rest, white when focused), not the accent
  colour, and stays bottom right. It was easy to miss. No icon. Not moved to the left or the middle: the controls' gradient
  is gone most of the intro, and subtitles sit in the middle.
- **Only the focused button skips.** It takes the focus when it appears (never from the controls), so A or Enter skips at
  once; the player keeps its keys around it (◀▶ seek, ▲▼ the controls).
- **The found intro and credits cut the seek bar** as chapters do.
- **Descriptions never name the app** ("Works when the app finds the intro.").
- **Where it looks:** the intro in the first quarter of the running time, at most 5 minutes; the credits in the last
  quarter, at most 10. An intro lasts 15 s to 3 min, credits 15 s to 10 min. All of it is tuned in one place, at the top
  of `src/core/IntroFinder.cpp`.
- **Chapters spare the work:** a file whose chapters name both the intro and the credits isn't analysed; with one of
  them, only the other is looked for.
- **No wrong skips before many misses:** an intro found by only one compared episode shows the button but is never
  skipped automatically; credits found that way don't move Up next.

### Films split over files

- **They play as one movie** (one Play button, one time, one place to resume), with the parts as chapters on the seek bar
  instead of tiles on the movie's page. The file name in the player's top bar follows the part on screen. mpv joins the
  files into one timeline. Discs can't be joined and keep their part tiles.
- **Nothing on the page says it is in parts** (no "2 parts" beside the year).
- **The chosen audio and subtitles stay the same in every part**, by language and title, also when the files list their
  tracks in another order. A part without that language plays its first audio track and no subtitles.
- **It is a switch in Experiments**, on by default; off, the parts are tiles again and play one after another.

### Copies of a movie

- **Files with the same TMDB match are one movie** (4K and 1080p, other cuts, on any drive), with a tile for each on its
  page, the best quality first. Without a match they stay apart: a name alone could join two films.
- **A tile shows a frame of its file**, with the quality and size under it ("1080p · 14.0 GB"), then the length and the cut
  ("2h 31m · Extended"): a long cut can't push the size out. No drive: it doesn't help to choose. The list of what to delete
  names it. Until the frame is there the tile shimmers; it never shows the movie's backdrop first and then switches. The
  same goes for episodes and parts without a still. Only a file no frame can be taken from shows the backdrop.
- **Each file has its own progress**, never shared, and the bar is only on the files that were started. The Play button
  follows the file played last; when that one is finished, or none was started, it plays the best.
- **Finishing any file marks the movie watched**; the others keep their progress. The tiles never dim.
- **Watched, favorite, category and chosen artwork are the movie's**, on every file, also on a drive that is away.
- **Deleting from Home asks which version**, or all; Remove takes the whole movie out and keeps the files. A single version
  is hidden, removed or identified from its own tile.
- **Deleting takes the folder only when everything in it is the title's own**: its videos, subtitles, artwork and .nfo. With
  any other file in it (a document, a photo) only the title's files go: a video in "Documents" must not take the documents.
- **It is a switch in Experiments**, on by default; off, every file is its own title.

### Name and logo

- **The app is Vaata** (Flatpak ID `io.github.figachit.Vaata`), renamed from its first name. The app icon is the
  "vaa/ta" wordmark in white on black (`steam/assets/Icon.svg`). Below 32 px the wordmark blurs, so the 16, 22 and 24 px
  icons are a solid white play triangle pointing down on black, which is also the V of the name (`Favicon.svg`).
- **Steam artwork is drawn by hand** (`steam/assets/`), not generated. The hero is plain black, with the logo centred on it.
- **The README has no banner**: a plain title, with the license and Qt badges under it.

### Developer mode

- Logs, the display details and the component gallery live in a Developer section of Settings, hidden by default. Tapping the version in About seven times turns it on (Android's way); "Turn off developer mode" in that section hides it again.
- Part of a film (audio, subtitle and delay) carries over when you go to the next or previous part; it is matched by language and title.

### One app at a time

- **Opening the app again brings the open window to the front**; there is no setting for it, as two copies would share one
  library and one log.

### Saved credentials

- **Keys and the OpenSubtitles password stay in the settings file, readable by its owner only**, not in the system keychain:
  a keychain can ask for a password of its own.

### Trailers

- **Trailers come from YouTube, and from Vimeo when there is no other**: Vimeo's robot check often refuses the app, and it
  doesn't pose as a browser to get past it. A trailer that can't play says why (not in your country, no longer available,
  refused, only on its website).
- **No JavaScript runtime or browser engine for trailers** as long as yt-dlp works without one.
- **Trailer subtitles and quality are what the site offers**: Subtitles lists Off, the manual captions and the video's own
  language automatic caption (no machine translations), and shows only if captions exist. Quality lists Auto and the
  heights found (up to 1080p, no AV1); a pick lasts for that trailer only.

### Dialogs

- **A path in a dialog is plain faint text under the message, not on a tile**: the grey box looked heavy, and a short
  path in a full-width box looked empty. A long path wraps onto centered lines. In the delete confirmation the path
  sits between the title and the message (it says which file), in File info under the file name.

### Sort and filter

- **Genre and Decade take several picks, in the same dialog**: A opens a page of the ones the library has, sliding in
  from the right as the player's audio tracks do (the dialog holds a `SidePanel`, no new modal). Sort by, Order and
  Show still change in place. A title passes a list when it has any of the picks (both lists must pass).
- **The genres are listed A to Z**, not by how many titles have them; decades newest first.
- **A filter or sort change takes titles out or puts them in, it does not rebuild the grid** (the covers blinked), and
  it starts the grid again from its first title; a library change (a scan) keeps the place.

### Title menu and new titles

- **No "Open details" in the title menu**: A on a cover already opens the page, and the menu is for what else you can do.
- **A new title is discovered by focusing or hovering it, in the library or in the featured row** (its outline and shine
  go). Opening its page is not needed for that: it was too much to ask.

### Other

- **A file nothing identified plays straight away (A) from Other**, with a frame of the video as its cover; its menu
  (hold A) has Identify, Change artwork (your own file, the folder's picture or None) and File info. An identified title keeps its page, also when it was moved to Other.
  Phone videos have nothing for a page to show.

### Motion

- **Focus and colour changes are snappy**: `Theme.anim` is 90 ms with an ease-out, everywhere, so a held D-pad never
  runs ahead of the highlight. It was 160 ms and felt too slow and smooth.
- **Durations are named by intent and keep the values in common use** (`Theme.dur`): a value used often stays, a rare
  one moves to the closest faster one, and the title page and Home's backdrop, logo and metadata timing is left as it
  was. A first pass that snapped everything to five steps moved too much.

### Picture framing

- **Two modes only, Fit and Fill.** Nothing that distorts the picture, and no steps in between.
- **A button that switches directly**, not a card: two options did not justify one.
- **Fill also leaves out black borders** that are part of the video, with no separate option.
- **Remembered** per movie, and per series for episodes.
- **An icon, not the words**, with the mode named in its tip.
- **The left of the player controls** holds framing, then what follows the episode, then volume; Subtitles and Audio
  are at the right, so the row is balanced.

### Controls and focus

- **D-pad focus is found by position, as in Flutter** (`FocusGroup`), not wired control by control with
  `KeyNavigation`; the setup wizard was moved first. Its bar always takes Down to the main button.
- **Button focus is flat**: colour only, no growing. Chosen over Compose for TV's 1.1× grow, compared side by side.
- **One Button, three tones** (neutral, accent, danger), each filled or quiet, all with the same states (rest, hover,
  focus, pressed, disabled, checked). IconButton is the round Button; a busy button shows a spinner in place of its
  icon; the tip is a Button prop. Tone colours are derived from one base colour each, as Android derives its roles.
- **Checked is tonal**, not a ring: a tint of the tone's colour with a label in that colour, as Android marks a
  selected chip; focused, the tone's solid pill. Chosen over a white-label wash and a wash with a ✓. Neutral's colour is white:
  a stronger white wash, chosen over a light grey pill (it keeps the tonal rule) and over adding a ✓; focused, on and
  off look the same.
- **Any button can be quiet** (no fill at rest); a quiet danger button keeps its red label, the Remove (trash) on a
  library folder row too.
- **A toggle whose icon has its own colour** (Watched green, Favorite red) shows "on" with the icon alone: no checked
  tint, the button otherwise looks as any other.
- **Focus on a list row** is a fill alone, not a ring (the ring read as too intense) and not a white bar. Its low
  contrast was accepted; High contrast keeps the ring. Pills, keys and buttons keep the white focus.
- **Tab count chips** invert against their surroundings in two steps: grey at rest, white when selected, dark on the
  focused tab.
- **Settings row height** has three sizes by screen (compact on the Deck, comfortable, roomy on bigger screens). The
  extra whitespace is for Settings only.
- **Caret** blinks.
- **Settings keys:** ◀ ▶ step the value of the focused row, and ◀ on the first value, or on a row with no value, goes
  back to the categories. B always goes back. Values do not wrap. There is no "press A to edit" mode (tried, dropped:
  it made rows inconsistent).
- **On/off is always a switch**, in Settings and in the player panels, never a row whose value reads On or Off.
- **A focused tab's count** is dark on its chip. A filtered tab shows "shown/total" in the normal chip, with no
  accent fill.
- **Search filters** are tabs with count chips, with no separate "N titles" line.
- **Tabs are one control** (Home's categories, a show's seasons, Search's filters): a quiet neutral Button. The selected
  tab has the checked wash, the others keep dim labels so it stands out, and the selected tab is the white pill while
  its row has the focus.
- **Tab selection follows focus everywhere**, Search's filters too: ◀ ▶ select the next tab at once (no move-then-A),
  so all three rows behave the same.
- **One text field look:** every `EntryField` (Search, Identify, Settings, setup) has the same opaque `surfaceHi` fill,
  not a translucent wash that changes with the backdrop (Identify's used to differ). Hover lifts it half a notch and
  focus a whole one; with the keys shown only the caret says "typing". Invalid is a red wash over any state, and the page
  clears it when the text changes; disabled fades the field to 38%.
- **On-screen keys and the field's buttons share Button's states:** a key gets hover (real pointer only), a firmer
  pressed look with the dip, the white focus key, and Shift-on as the neutral checked wash. The keyboard and Clear
  buttons in a field get the same hover and pressed steps.
- **One state resolver, `Pressable`:** Button, KeyCap and FieldAction share one `look` (rest, hover, clickFocus, focus,
  pressed, pointerPressed, disabled), so a custom control only draws; Switch, built on Qt's Switch, keeps a small copy.
- **Adjustable rows use the Stepper pill everywhere** (Settings and the player panels), always visible, not ◀ ▶ text
  that appears on focus; a long value is cut with … inside the pill. Panel rows use the real Switch too.
- **One row family:** SettingRow and FormRow share ListRow (states and fill) and RowControl (switch, stepper, select,
  value at the right edge). A row clicked or tapped keeps its fainter fill under the pointer; only the keys and the
  controller give the full ring. A row can be disabled (dimmed, takes no click). A stepper at the end of a range
  that does not wrap dims that segment. The folder's trash is an IconButton.
- **One dialog layout (Dialog, DialogActions):** art, title, text, content, then the actions. One action is a centered
  button; two are equal buttons side by side, the main one on the right and Cancel on the left (chosen over a Material
  end-aligned row and a full-width stack); more than two, or two labels too wide for half the card, stack with the main
  one on top. Widths 420, 560 or 720. Art, title and text are always centered. Focus
  starts on the first safe action (never a danger or hold one); only the main action turns amber, and only while
  focused; B, Escape and a click outside cancel. A multi-step flow (the setup wizard, the key editor) keeps its own
  Back / Continue bar.
- **Spring motion (Spring, Theme.spatial*/effects*):** things that move or press use a Material 3 spring instead of a
  duration, so a second press or a D-pad repeat bends the motion instead of restarting it. Calm by default (damping
  0.9, no wobble in lists); the bouncier `spatialFast` (0.6) only for small playful answers: button, key and switch
  dips, the switch thumb. The dialog card settles with the calm one. Colors and opacity keep their short fades.
- **A dialog that leads to another keeps its backdrop:** a choice that shows more choices (More…) changes the same dialog
  in place, and one that opens another modal (Identify, Artwork, File info) swaps without fading the first out, so the
  dimmed page never flashes between them.
- **A tab with no count** is only as wide as its name and padding: the hidden chip leaves no gap.
- **Fullscreen** is a setting (off gives a movable window, F11 works anywhere) and is hidden in Gaming Mode.
- **Network shares** are mounted by the system and listed in the folder picker. The app does not speak SMB itself.
- **Folder picker:** an icon column, a divider between places and folders, and a chevron on what opens.
- **Quitting:** B on Home asks first by default; Settings, Ask before quitting, turns that off. (Android TV forbids exit
  confirmation; kept as the default here.)
- **Back on screen:** the player keeps its ← at the top left for touch and mouse, though Android TV says not to show
  one.
- **Action rows** in Settings are plain rows, not a button inside a row (on trial: may go back to buttons). The one
  exception is a library folder's Remove, a red trash icon button: a mouse had no way to remove a folder. It has no
  tooltip (dropped: the trash reads without one).
- **Mouse and keyboard on a desktop keep the TV look**, with controls built on Qt Quick Controls' behavior instead of
  hand-made ones (not Kirigami, not a desktop style).
- **A click on a Settings row does not change it:** the switch, the ‹ › arrows and the options do. ‹ › are always
  shown, in one pill like the options, not only on hover.
- **After a click, a faint fill** marks the focused row or button; the full look returns with the next key.
- **Space works like A and Enter** everywhere, holds included (a poster's menu, Hold to delete), also in the player: there it acts on the focused control like A, and plays or pauses only when the seek bar has the focus or all the controls are hidden. The player's side panels and Go to time select with it.
- **The hint bar is for keys, and for the mouse only over a hold:** key hints show when navigating with a keyboard,
  controller or TV remote. With the mouse, the same bar shows only while the pointer is over an item that has a hold
  action (a poster, a category tab, a season tab, an episode): `Click Open`, `Hold click More options`, `Right-click
  Back`, as text pills, each item in its own words. Nothing for other controls. Right-click stays Back.
- **Holding a season tab** opens a dialog with that season's actions.
- **Use default** is a visible button on the artwork screen, shown only when there is a default to go back to.
- **The artwork screen has no badges on its pictures.** Two centred caption lines under each (as under covers): its size
  first, then "Your file" (a picture the user chose) or "From folder" (the one next to the video), and "In use" in the
  accent. TMDB's pictures carry their size alone, so the word isn't repeated on most of the row. Chosen from a preview
  page over a folder icon, a top-right badge and group headings.
- **"Choose a file" is a tile in each row**, right after None, and stays after a file is chosen; the app keeps one copy
  of the user's own per cover and per backdrop, scaled down to what it shows. Use default deletes it.
- **An episode's still is changed the same way** ("Change artwork…" in its menu): one "Stills" row. Season covers are not pickable yet.
- **Every text is one of the type roles**, no sizes of a screen's own: the setup wizard's heading is `page` (was 36 px)
  and its text `body` (was 19 px); Identify's result titles are `body` (was 18 px), their facts and plot `caption`
  (was 14 px). Small uppercase headings use `upper` (1 px spacing).
- **A show's page keeps the show's backdrop** whichever episode is focused: a still is soft at full screen and may give
  the episode away, and its tile already shows it.
- **None means the plain placeholder**: a cover, backdrop or still set to None shows the tinted tile (or the plain
  background), never a blurred stand-in from the other pictures or a frame of the video.
- **Removing a library folder with ◀ ▶:** ◀ past the first folder type moves to the trash button, A removes (after the
  confirmation), another ◀ goes back to the categories.
- **Touchpad scrolling glides** and slows to a stop after the fingers lift, on every view that scrolls. A new scroll or a click stops it.
- **An arrow press always shows the focused tile**: it stops a glide and brings the tile back when it was scrolled away,
  also when the focus can't move further. Scrolling alone never moves the focus.
- **Experiments in Settings** hold switches to try before deciding. The section is hidden while there are none (the Favorites tab graduated to a normal feature). Now it holds the empty screen style: Ripple (swaying violet and blue bands, 0.5 speed) or Quiet (grey-blue patches fading toward the edges, 3x faster), both with 5px dots; they were picked from a preview page. All is always there; a switch to hide it was removed as redundant.
- **The Favorites tab is first on Home, shown only while there are favorites**. All stays where Home starts and where it goes when the last favorite is removed on that tab; Browse all opens All. Named "Favorites", not "Favs".
- **Viewing distance and Interface size replace TV or handheld.** Close, Desk and Couch (Auto reads the screen and gives Close or Couch, never Desk) set what the guess used to: the base interface size is 1.0, 1.0, 1.1 (Interface size is a step on top of it: Smaller, Default, Larger, Largest, with no Auto); TV safe area Auto is off, off, on; the volume button Auto is shown, shown, hidden; row spacing is compact at Close, by screen size otherwise. Desk is a monitor at arm's length.
- **A pop-out list one row too long shows every row** instead of scrolling: a single hidden row gets no edge fade, so
  nothing said it was there (the illustration colours hid Amber). Longer lists show 6 and scroll.
- **"None" is always the first tile of each artwork row**, while TMDB's list loads, when it fails and when TMDB has
  nothing: it needs nothing from TMDB. A failure is a toast, not text on the screen; nothing found is said by the
  heading's count (0), no message.
- **The simple tiles keep their own looks** (chapter thumbnails, notices, picker and wizard rows, the time arrows): they
  share only their mouse logic (`TapArea`), not `Pressable`'s standard pressed and after-click looks.
- **Every picture on screen loads like a browser's** (`Picture`): a new size of the same picture keeps the old one until
  the new one is ready, so a resize never flashes a placeholder; a different picture shows the placeholder until it loads.
- **A picture that won't load shows a default look** (`PictureFailed`): a dark box with a small dimmed picture icon, chosen
  over a plain box so the failure reads clearly. Screens with their own failure look (covers, backdrop, logo) turn it off.
  Chapter thumbnails keep it, though they rarely fail; the loading logo falls back to the title's name, not a "Loading" text.
- **The app opens on finished pictures.** The window stays hidden until the first screen's covers, backdrop and logo are
  decoded from disk, at most 0.4 s (Steam's loading screen covers it on the Deck), instead of showing placeholders first.
- **A picture shown once is shown at once after that.** Like a browser's image cache, the app holds the pictures it has shown (covers, stills, logos, backdrops) decoded, up to 256 MB, and lets the oldest go first (ArtKeeper). Coming back to a title, narrowing a search or switching a tab never shows a placeholder for a picture already seen. Qt alone keeps only about 2 MB, which is not enough for a media library.
- **Artwork is fetched when it is shown, except for the featured row.** Every title's details come from TMDB at once (search and categories need them), but its pictures are downloaded only when a cover, backdrop or title page shows them. The featured row (the immersive view) is the main way in, so its pictures are fetched as soon as the row is known, and the backdrops two tiles either side of focus are decoded ahead: moving along it never waits. In the library grid a backdrop waits for its cover to be focused. Frames of the video are also taken only for what is shown.
- **"Keep as a plain video" is on the Identify page** (films only), under "Use ... as title", quiet, not up front: a wrong match is an edge case. It sets the file's own name as the title, moves it to Other, clears what TMDB gave and locks it, so rescans leave it. Picking a real match in Identify undoes it.
- **TMDB is asked only when needed:** once to match a title, then again only when its page opens and its details are older than 30 days (7 for a show still airing). No refresh in the background: film details hardly change. "Refresh info" in a title's More... asks for that title at once.
- **A button glyph's letter is centred by its ink, on whole pixels:** when it can't be exact, it sits half a pixel left
  rather than right (chosen over a true centre on a half pixel, which is softer).
- **Hint labels are white** (`text`), "Hold" a notch below (`textSoft`): grey labels were hard to read on the frosted strips
  over bright posters. Only existing colours; the glass bars keep their 62% tint.
- **Home's notices fold into a stack:** with several at once, the first shows whole and the others peek out below it as
  thin edges. Focus on one (▲ from the row, ▼ from Search) opens the list; leaving folds it. In front, what asks for an
  action: an unplugged drive, then the TMDB key, then a new version, then the status. On the immersive view the hints sit on a pill in the
  notices' own look (`glass`, `pillH`). They are not a notice and never stack: while they show they take the folded
  stack's place, and with the stack open they come first, the notices under them.
- **"Remove from featured"** in the title menu of Home's featured row only: the title leaves the row (still in the library)
  until it is played again, a show by any of its episodes. A new title removed before playing stays out until played.
- **Back comes first in a row of buttons** (left), the main action after it: Back, Try again. Dialogs already put
  Cancel or Close on the left. Focus still starts on the main action.
- **Keyboard keys in hints are light with dark text** (Enter, Esc, F10), the same fill as the Steam Deck buttons: one light
  button look for both, and it reads as a key. Flat, no keycap edge. Mouse hints keep their dark chip.
- **A window resize never flashes pictures:** the covers are asked at another size a moment after a resize (1.5 s, when the
  size step changes), and that is the same picture: the old size stays on screen until the new one is ready, and the
  backdrop does not cross-fade or settle again for a changed cover address, nor when a frame was taken of a title that has
  a backdrop.
- **The focus ring reaches 1 px under the cover's edge:** the cover's corner mask is soft by a pixel, and without the overlap
  a thin dark line shows between the ring and the cover. The ring still shows 3 px outside.
- **A keyboard key's label is rounded up to the next whole pixel when centred:** the measured ink is a little narrow at
  its left, so rounding down left more space on the right.
- **The favourite badge's heart is centred in its circle:** measured by its ink, centring the 14 px box does it; a lower or a left offset looked off.
- **A missing TMDB key is a notice, not a dot:** a pill among Home's notices, "Add a TMDB key to get covers and info", that opens Settings on the key row and goes once the key works.
- **Text fields take the mouse:** a click puts the caret there, a drag selects, a double click selects a word, Shift+click and Shift+arrows extend, Ctrl+A selects all, Ctrl+C and Ctrl+X copy and cut, and typing, Backspace, Delete or a paste replace the selection.
- **No hearts on the Favorites tab:** everything there is a favorite.
- **A season tab shows only the number of episodes,** in its one chip. With new episodes the whole chip turns the accent colour, with no "+N" and no second chip. A fully watched season has its ✓. This is the user's call over the colour-is-never-the-only-signal rule: the new episodes themselves say "New".
- **The mouse's hint bar waits for the pointer to rest:** 700 ms on an item before it shows, so crossing the screen does not flash it. Once showing, moving to the next item swaps the words at once; after the pointer has been over nothing for 400 ms it waits again.
- **The hold ring waits longer for the mouse:** 300 ms after a press (150 ms for keys and the controller), so an ordinary click never flashes it. The hold still fires at 550 ms.
- **No item over the whole window:** the cursor hides at rest through the application (KeyInjector), not through an item with a HoverHandler on top of the page, which takes the hover from every item under it. The hint bar has the same height shown or hidden, at every screen and Interface size, so pages anchored to it never move.
- **Hold actions are on the hint bar:** a softer "Hold" (`textSoft`) before the button (`Hold A: More options`) on Home, a show's page and Search, beside the ☰ and X entries.
- **Search's header is frosted** like Home's category bar: the results run under it and show through blurred.
- **Use defaults** sits at the right of a Settings section's title, shown only while something in it differs from its default; it asks first and lists what goes back. ▲ from the first row reaches it.
- **Named choices pop out** in a list under their pill, not in a dialog, with the colour dot for the accent colours.
- **Season tabs** are the same pills as Home's categories, not Android TV's bar-indicator tabs.
- **High contrast** is a setting, off by default.
- **Recent searches** end in a Clear entry, since the TV is shared.

### Text entry and Identify

- **Keyboard:** A to Z, seven to a row, digits on top, no done key (☰, Enter or the Search button finish), and a
  Paste key only while the clipboard has text.
- **Field:** the keyboard button sits inside the field before the text and Clear inside at the right. Settings editors
  have Cancel and Save buttons under the keyboard, not beside the input.
- **Identify** has two panels. Movie and Series sit beside the title, the original names are plain selectable text,
  Search is a full-width button under the keyboard with "Use … as title" below it, and result rows are compact with
  rating, genres and director on one line. Loading shows a breathing magnifier, and covers show a shimmer.

### Words

- **TMDB and IMDb ids in file names (`{tmdb-949}`) are not read**: not needed.
- **Identify** stays the name of the action (not "Fix match"). Results say "matched".
- **Technical names kept** where a row states a measurement or a setting: Bitrate, Track, External, Forced,
  Unknown, Downloaded, Delay, "Back 30 s", Accent color, and the Keyboard and Clear buttons.
- **The TV turning off pauses the video** (HDMI-CEC), under "Pause when away". It stays paused when the TV comes back.
- **A folder called "Movies" or "TV Shows" decides between movie and episode when the file names don't** (user's idea). It
  breaks ties only: a clear name and the type set in Settings win. It adds nothing to the TMDB score.
- **Autoplay asks "Are you still watching?"** after 3 episodes in a row with no input (Settings, on by default). Not by
  time: one episode may be very long. The Up next card asks, during the credits and without a countdown, so there is one
  prompt and not two. The question is a strip in the accent colour on top of the card: it should grab attention, and in the
  title's place it read as the name of an episode. The next one never starts until someone answers. Stop and B leave the player.
- **Resuming goes back 3 seconds**, to pick up the scene; there is no setting for it.
- **A show not watched for half a year leaves next up**; it stays in the library, and new episodes bring it back.
- **The screensaver is one setting for on and delay** (Off, 2, 5, 10, 30 minutes; 5 by default, on every screen, as those an
  OLED needs it for won't look for it). It shows backdrops only, no titles or time. The input that ends it does nothing else. It never starts over a playing video.
- **HDMI-CEC** keeps its name in messages, with a plain explanation next to it.
- **One name per idea:** Series, drive, Close on error dialogs, "Resume 29:33". The quit dialog asks only
  "Quit Vaata?".

### Layout and product

- **Covers per row** goes up to 9, and the minimum cover is 110 px so the Deck really shows 9.
- **Titles under covers** has no show or hide animation: the switch is in Settings, where the grid can't be seen.
- **About** shows the app, mpv, FFmpeg and Qt versions, and "Licenses and credits" opens a dialog (not a page) that lists everything else,
  left aligned, one compact line each.

- **Immersive list** is the name of Home's backdrop, info and row (`ImmersiveBackdrop`, `ImmersiveInfo`, `ImmersiveRow`),
  after Android TV's pattern. The backdrop is cropped from the top right so the subject stays clear of the text.
- **Immersive list spacing:** the gap between the logo and the metadata row is the same for a logo and for the text
  fallback.
- **Covers follow the screen, not the text size**: seven across on a TV by default, though Android TV suggests about five. Settings,
  Appearance, "Covers per row" (Auto, 5 to 8) lets people choose; a count the screen can't fit is held back, never squeezed.
- **TV safe area:** 5% at the sides, as Android TV; top and bottom keep tvOS's 60 pt.
- **Viewing distance** (Auto, Close, Desk, Couch; it replaced Display) decides the base interface size and the Auto of TV safe area and volume button together, since all three
  follow how far you sit (the line above gives each). Auto reads the kernel's display connectors (an external screen alone, or the only one showing, means Couch; only
  the built-in panel means Close; a sleeping screen never changes the answer), not the pixel count or ppi: under gamescope Qt reports a made-up 96 ppi, and a TV can
  have the Deck's resolution. The screen size is the fallback when the connectors can't be read. Settings, About shows what
  was read, for checking on a TV.
- **Qt stays on 6.11** (the KDE runtime has no 6.12).
- **DESIGN.md holds design only**: no screen walkthroughs or how-the-app-works notes.
- **README Usage** names the TMDB key and nothing else about first start.

### Updates

- **Downloads are on GitHub Releases, updates on GitHub Pages** (`/vaata/flatpak/`, an address that never changes; the
  rest of the site is free for a website). Not on Flathub for now.
- **The app never updates by itself**: it looks for a new version at the start (a switch in Settings, About) and installs
  only when Update is pressed.
- **A new version is a notice on Home** that opens the Updates row in Settings, About, and installs nothing. Its cross
  hides it until the next version.
- **The system's question comes in setup, as a step of its own.** Gaming Mode can't show it, so there the step is left out
  and Update says to allow it in Desktop Mode.
- **No restart after an update**: "Close Vaata" or "Later", and never over a film. A restart from the app left a black
  screen in Gaming Mode.
- **Until 1.0.0 everyone gets the alphas**; after it only stable versions are offered, and alphas are downloads.

### First-run setup

- **A wizard, one question a screen**, not a checklist: how you watch, folders, TMDB key, OpenSubtitles key, updates, done. A
  controller handles one choice at a time best, and it is a one-time screen.
- **No app name in it.**
- **"Where will you watch?" is three cards** (Handheld, TV, Desktop, each with an icon, a line of what changes and a
  "Detected" tag on the guess), not a row of pills: chosen from the mockup. Likewise from the mockup: the key step's
  QR beside three white lines and an amber "Waiting" dot; a green panel for a key that works (masked, at most three
  groups and the last four, so it never overflows); a Welcome with a small amber label and no picture; a Done in the
  Welcome's shape (green check and label, big title, a line, chips for what was set, the scan bar); Back at the left
  and Continue at the right; the button hints (A, B, Y) at the bottom of the screen, always shown. Buttons keep the
  app's own look: no extra ring on Continue.
- **Folders are rows, not buttons**: a checkbox, the name on the left, the path on the right. "Browse" is a button and
  opens the folder list inside the same dialog (B goes up, then back to the rows), not a page over it. Typing the key
  uses the on-screen keyboard with no Check key button.
- **"Use a different key" and the OpenSubtitles key use the phone code too**: the same QR view (the page asks for that
  one key only), with typing as the other way; the OpenSubtitles step stays optional.
- **Focus and choice share one look: plain white** with dark text (device cards, folder rows). The chosen card stays
  white after focus moves on; a ticked folder is told by its accent checkbox, not by a coloured outline or tint.
- **Numbered steps** use tabular figures (`tnum`), so the text after each number lines up. Body copy is
  held to about 75 characters a line.
- **A refused replacement keeps the old key**: after "Use a different key", a key TMDB refuses is undone and a line
  says the working one is kept.
- **In the file browser B goes back the way you came**, like a browser's Back, and closes where the browser opened, so
  leaving takes one press when you haven't moved. Going up is the "Up one level" row. Chosen over B always closing and
  over a separate close button.
- **Downloaded subtitles never replace a file**: beside "Movie.en.srt" the next one is "Movie.en.2.srt".
- **OpenSubtitles asks for the API key only.** The account (username, password) stays in Settings: the app works
  without it, so first run does not ask for a password.
- **In Settings, the key dialogs (TMDB and OpenSubtitles) have a "Use my phone" button** under the field, on its own line,
  that turns the same dialog into the code view (B or "Type it instead" goes back), not a separate row and not the
  wizard: chosen over the code always beside the field and a phone icon inside it.
- **The TMDB key comes from a phone first**, with a QR code, and typing is the fallback: typing 32 characters with a
  controller is the worst moment of first run.
- **The phone code always uses port 27480** (the next two when it is taken), so a firewall can allow it once. After 20
  seconds without a phone the panel names the Wi-Fi and the port. The app doesn't read the firewall's rules first: that
  needs access to all of `/etc` and to firewalld, only to show the hint sooner. No server on the internet in between:
  keys never leave the home network.
- **The phone page names Vaata, links to where the key is made and refuses an empty field**, with no JavaScript. "Sent"
  sends people back to the screen, because only the app can tell if the key works. Once opened, it stays up for 30
  minutes instead of 5: making an account takes a while.
- **Run again from Settings, About** ("Run setup again"). It starts from what is set and never removes a folder or a key.
- **Opens only on a fresh install.** An install that already has a folder or a key is marked done and never sees it.

## Checking a change

- Fullscreen at 1280×800 (`flatpak run io.github.figachit.Vaata --script "…; shot <file>"`), and a TV size when layout changes.
- Whole pixels at both sizes (Whole pixels).
- Walk it with the D-pad (every control reachable, both ways) and with the mouse (hover on everything clickable).
- New colour pairs: compute the contrast ratio.
- `scripts/check.sh` before committing. qmllint must be clean.
