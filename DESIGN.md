# Kinazala design

How Kinazala looks and moves, and why. The values live in `qml/Theme.qml`; this file explains the roles and
rules behind them. Update both together.

## The idea

A ten-foot, controller-first library on a dark frame. The artwork (posters, backdrops, logos) carries the
colour and the mood; the interface stays neutral and quiet around it, with one accent the user chooses.
Two kinds of screens:

- **Browsing** (Home, title page, artwork): the art leads. Backdrops fill the screen, covers are the content.
- **Operating** (Settings, side panels, dialogs, player controls): scanability and clear focus come first.

Reference points are Steam's Big Picture / Steam Deck library (glass bars, pill tabs, controller hints),
without copying it.

## Character

Kinazala's emotional range is calm and confident, like a good home cinema: it remembers where you were and has
the next thing ready.

**Thesis:** Kinazala should feel like it's paying attention: it knows what you watched, what's next, and when
you'll finish.

Delight comes from being one step ahead at the moments that matter, never from decoration:

- **Proportional to the moment.** Things that happen every day (opening the app, favoriting, marking watched)
  get quiet, certain feedback only. Rare, earned moments (finishing a season or a show, the first scan of a new
  library, a drive coming back) may say a little more.
- **Never in the way.** No sound over a playing film, nothing that blocks or delays the task, nothing that can't be dismissed at
  once; it must still feel right the hundredth time.
- **Truthful.** Progress shows real counts; wording never claims more than the app knows ("That's the last
  episode", not "You've watched everything").
- **Kinazala's own materials:** the show's logo and backdrop, the aurora, the accent, plain short sentences. No
  stock whimsy, no exclamation marks.

The moments in the app now:

- **End of a season:** the Up next card reads "That's Season 1 · Up next"; autoplay carries on as usual.
- **End of a show:** the final frame dims under the show's logo and "That's the last episode."; back to the show
  by itself after a few seconds, or at once with A or B.
- **Empty library:** the aurora (in the accent's hue) behind "Your library is empty"; the folder picker lists SD
  cards and USB drives first.
- **First scan done:** "Your library is ready: 31 movies, 1 series".
- **Working:** "Getting artwork and details · 12 left" counts titles, not requests.
- **A drive comes back:** "SanDisk is back: 33 titles, with your progress". Watch state was kept all along; the
  toast says so.
- **Errors** lead with what happened and the likely cause, in plain words ("Couldn't play this file. It may be
  damaged, or on a drive that was removed.").

## Sizing

Everything is sized for the Steam Deck (1280×800, 7") and scales with `Theme.px()` for TVs (see Layout).
Check every change fullscreen at 1280×800: a window on the desktop is shorter (1280×722) and hides problems.

## Colour

### Strategy

Restrained: a near-black canvas, three text levels, one accent. The accent marks what you act on and where
things stand (actions, progress, selection, the rating). It is not decoration: if everything is accent,
nothing is. No artwork-derived tints and no extra brand colours; the posters already supply colour.

### Roles

| Token | Value | Role |
|---|---|---|
| `bg` | `#0B0D11` | Canvas |
| `surface` | `#161A21` | Panels, dialogs, empty tiles |
| `surfaceHi` | `#222833` | Raised surfaces, toasts |
| `text` | `#F2F4F7` | Primary text, values, the details line |
| `textDim` | `#A3ACB9` | Secondary text: descriptions, unselected tabs |
| `textFaint` | `#7E8796` | Captions and metadata: years, runtimes, setting descriptions, section headers |
| `accent` | user choice | Primary action, progress, selection, the ★ rating |
| `accentText` | computed | Text on accent fills |
| `danger` | `#E5484D` | Red text and icons |
| `dangerFill` | `#D13438` | Filled destructive buttons (white label) |
| `good` | `#46A758` | The Watched button's ✓, valid status |
| `scrim` | `#CC0B0D11` | Behind dialogs |

Accents (Settings → Accent colour): Amber `#F5A524` (default), Coral `#FF6B5B`, Rose `#F0609E`,
Violet `#9D7BFF`, Sky `#3BA7FF`, Mint `#2FD4A0`.

Translucent white fills, by role (never as literal `Qt.rgba` in a screen):

| Token | Alpha | Role |
|---|---|---|
| `fillSubtle` | 0.08 | Quiet resting tiles (keyboard keys, time fields), list-row hover |
| `fillControl` | 0.10 | Resting buttons, tab hover |
| `fillSelected` | 0.16 | Selected while focus is elsewhere (tabs, chips); hover on stronger items |
| `fillStrong` | 0.24 | Button hover, focused quiet tile |
| `track` | 0.25 | Empty part of progress and volume bars |
| `trackOnArt` | black 0.45 | Empty part of progress bars over covers and stills (with a dark hairline round the bar) |
| `glass` | `surfaceHi` 0.78 | Notices floating over artwork (Home, top left) |
| `hairline` | 0.12 | Thin borders on dark panels |

### Where the accent goes

- **Yes:** the primary button (Play / Resume), progress and volume bars, the seek offset while scrubbing,
  "In use", "Now" and "Up next" labels, the unwatched-episode count, the keyboard's Results key, the ★ rating.
- **No:** metadata lines (they are `text`, with only the rating in accent: `Theme.metaLine()`), setting values
  (`text`), paths and other plain information.

### Contrast

WCAG AA, checked with computed ratios, not by eye: 4.5:1 for text, 3:1 for large text (≥ 18.7 px bold) and for
icons, controls and focus indicators.

| Pair | Ratio |
|---|---|
| `text` / `textDim` / `textFaint` on `bg` | 17.6 / 8.5 / 5.4 |
| `textFaint` on `surface` / `surfaceHi` | 4.8 / 4.1 (captions on raised surfaces only) |
| `accentText` (dark) on the six accents | 5.9 – 9.8 |
| White on `dangerFill` | 4.9 |
| Count on the focused tab pill (black 60%) | 5.5 |

- `accentText` picks whichever of dark (`accentInk`) or white contrasts more with the accent
  (`Theme.contrast()`); a new accent needs no special case.
- A colour that fills (a button) and a colour for text are separate tokens when one value can't pass both
  (`danger` / `dangerFill`).
- Colour is never the only signal: badges have text or a shape (✓, ♥, "In use"), destructive buttons a label.

## Typography

### Family and weights

Inter only, embedded (`fonts/`, loaded in `main.cpp`) and set as the application font, so every text uses it
without naming it. Four weights, each with a job:

- **Bold:** page and row titles, category tabs, badges.
- **SemiBold** (`Font.DemiBold`): buttons, cover titles, setting values, labels.
- **Regular:** body and secondary text on the Deck.
- **Medium:** the same text when it's larger (Text size Large or Larger, or Auto on a TV): the application
  font becomes Inter Medium (`main.cpp`), so text that doesn't ask for a weight reads better across a room.

No other weights: anything else would be synthesized.

### Scale

| Token | px at 1280×800 | Role |
|---|---|---|
| `fontCaption` | 12 | Badges, metadata under covers, timecodes, the player's codec line |
| `fontSmall` | 13 | Hints, section headers, setting descriptions (the smallest reading text) |
| `fontBody` | 16 | Body, buttons, list rows, descriptions |
| `fontTitle` | 22 | Row and section titles, dialog titles |
| `fontPage` | 32 | Page titles (Settings, Search, Artwork, Identify, …) |
| `fontHero` | 46 | Title names where there is no logo (40 × at least 1.15; Larger on a TV: 52) |

Deliberate exceptions: category tabs 17 px Bold (the Steam-style tabs; not text-scaled, they're large enough
on a TV as they are), cover placeholder titles 18 px,
the pause glyph 30 px. Anything else uses a token.

### Text size (the TV case)

On top of the layout scale (`Theme.px`), every font size is multiplied by `Theme.textScale` (`Theme.fs(v)`;
a font size never uses `px()` directly). Settings → Appearance → Text size: Default 1.0, Large 1.15, Larger
1.3; **Auto** is Larger when the picture isn't on the Deck's own 1280×800 screen (the same test as the TV safe
area) and Default on the Deck. Why: tvOS asks for body text of at least 29 pt and titles of 48 pt on a 1080p TV
seen from 2.5–3.5 m. Kinazala's layout scale alone gives ~22 px body and ~30 px titles there; Larger brings body
to ~28 px and titles to ~39 px, close to those minimums, while the Deck (held at arm's length) keeps its sizes.
Layout boxes (rows, pills, buttons) don't grow with it; they are sized to fit Larger text.

### Rules

- Reading text is never below 13 px; 12 px is for captions and data only.
- Descriptions keep a readable measure: about 65 characters per line (`fontBody * 34` wide on the title page).
  Line spacing there is `lineHeight: 1.15`, which is 1.39× the font size with Inter's own 1.21 line metrics.
- All-caps labels get `Theme.capsSpacing` (1 px) of letter spacing.
- Numbers that change in place or line up (times, counts) use tabular figures: `font.features: { "tnum": 1 }`.
- Long text shortens with an ellipsis (titles, headings) or wraps to a fixed number of lines (descriptions,
  setting descriptions: two lines), never overflows.
- Hierarchy uses size, weight and colour together; adjacent roles differ in more than one.

## Words

Plain, short and direct, in US English ("favorites", "color"), sentence case, no exclamation marks.

- **Buttons and menu items** say what happens, verb first, in two or three words: Play, Start over, Mark
  watched, Add to favorites, Remove from library. The same action has the same words everywhere (title page,
  title menu, episode menu, hints). A label ends in "…" when it opens more choices before anything happens
  (Identify…, Move to category…, Remove from library…), never when it acts at once.
- **Toggles** name the action while off and the state while on: Mark watched → Watched, Add to favorites →
  Favorite. In menus and hints, the action either way: Mark watched / Mark unwatched. Never "Toggle".
- **Resume** names where: "Resume from 29:33" for a film, "Resume S1:E2" or "Resume Part 2" when there's a
  strip. Going back to the start is always "Start over".
- **Dialogs:** the title is the question or what happened ("Remove “Gilda”?", "Couldn't play this file"); the
  confirming button repeats its verb ("Remove", "Delete permanently"); **Cancel** abandons a pending action,
  **Back** leaves an error or a page. No "Yes/No".
- **Toasts** state the result in the past or present, with the title in quotes: "“Gilda” removed from the
  library", "“Mirror” is now a series". Errors lead with what happened, then the likely cause or fix.
- **Hints** under the screen are one or two words per button (Open, Options, Back, Adjust for ◀▶, Change for A
  on a value), and match what the button does right now ("Mark unwatched" on a watched episode).

## Icons

`Icon.qml` draws every icon as a vector path (Qt Quick Shapes), from **Tabler Icons** (MIT,
`licenses/tabler-icons.txt`): 24×24 grid, 2 px stroke, round caps and joins; Play, Pause, Next episode and the
heart come from Tabler's filled set. A new icon is taken from Tabler first (paste its path data, drop the empty
`M0 0h24v24H0z` frame). The only ones of our own are Autoplay and Stop after this (an arrow that carries on, with
a play or stop mark), drawn on the same grid and stroke. Audio is Tabler's waveform. Text marks (★ rating, ♥ and
✓ in season tabs, ◀ ▶ on adjustable rows) are still font glyphs.

## Sound

Interface sounds are quiet confirmations, never decoration (`UiSounds`, Settings → Appearance → Interface
sounds). One sound per press, the most telling of what it did (toggle, remove… over a plain move); only in
answer to the user (a page loading stays quiet). Pages and menus/dialogs have their own open and close sounds,
which replace the click or B that caused them; in the player only while paused. Sounds are WAV files named by cue in `sounds/` (UI SFX "zen", CC0), so a set is swapped by replacing
files. A new interaction reuses an existing cue; a new cue needs a rank in `UiSounds.cpp`.

## Layout

- `Theme.px(v)` scales a 1280×800 design value to the screen (`min(width / 1280, height / 800)`, at least 0.6).
  All sizes go through it.
- `gutter` 48 px on the sides of every screen; `radius` 8 px for tiles, panels and buttons' corners.
- **Home grid** fills the width between the gutters: the column count keeps covers nearest 150 px, then
  whole-pixel cells stretch them slightly (under ±8%) so the columns end exactly at both gutters. Fractional
  cell widths make the grid drop a column; keep cells whole pixels.
- **Covers** are 2:3, backdrops and stills 16:9. Images are decoded at their displayed size
  (`sourceSize.width ≈ shown width × 1.15`); TMDB posters are fetched at w342, so covers stay sharp up to ~340 px.
- **Title page:** the cover is as tall as the info column beside it, so its top meets the logo and its bottom
  the buttons.
- **Artwork picker:** two titled rows that scroll sideways, Covers then Backdrops.

## Surfaces and states

- **Focus:** the focused item grows by about 16 px (whatever its size) and gets a 3 px `text`-coloured ring that
  sits *outside* the image (radius + 3). Outlines drawn on top of a square image show its corners past their
  rounded ones; keep rings and the accent "In use" outline outside.
- **Covers, stills and artwork thumbnails** have slightly rounded corners (`coverRadius`, 4 px, drawn with a
  mask by `RoundedImage`); their focus ring and hold outline sit 3 px outside at 7 px, so the curves are concentric.
  Every cover has a 1 px `hairline` (white at 12%) just inside its edge, so dark art doesn't melt into the
  dark background.
- **Pills** for tabs and selections: focused = `text` fill with dark text; selected while focus is elsewhere =
  `fillSelected` with `text`; hover = `fillControl`.
- **Glass bars** (`GlassPanel`): the Home category bar and the bottom hint strip while browsing. A blurred,
  tinted live copy of the grid scrolling under them (blur at half resolution, on a solid `bg` base, tint `bg` at
  62%). Content scrolls under them; margins keep the focused cover and the first and last rows clear.
- **Home's controls:** Search is a magnifier at the top left and Settings a gear at the top right, in the same
  corners on the hero screen and while browsing (where they ride in the category bar, flat and dim). On the hero
  screen they have a translucent dark fill (`panel` 45%) and a full-white icon, so they read over any artwork
  (nothing else up there to read them on, as for the notices under Search); the hint bar is centred between them (both widen
  when their key hints show). The categories stay a plain centred group. ◀ past the first category reaches Search, ▶ past the last
  reaches Settings; ▲ from the row reaches Search. Y (or typing) still opens Search on the hero screen, View opens
  Settings.
- **Hints** (button glyphs) stay hidden until they would help (two unhandled presses within 4 s), then fade in.
- **Badges** (`Badge`): one size and shape (22 px pill, 12 px semi-bold, even-width digits, 6 px from the edge)
  in four kinds. *Current* (accent, dark text): the one in use, e.g. Now on a chapter, In use on artwork.
  *New* (the same amber): what arrived since you last looked, see below; the word or the "+" says which of the
  two. *Favorite*: a red circle with a white ♥. *Neutral* (bg at 80%, hairline edge, white text): information,
  e.g. a show's watched of all, an image's size. Placement by meaning: state at the top right, the heart always in the
  very corner and other state to its left; facts at the bottom right; the progress bar along the bottom; the top
  left stays empty (posters often put their own title art there).
- **New titles** (arrived in a later scan, never focused; the Home grid only): a soft light outline (text at 40%,
  2 px, not the accent: a hint, quieter than a favourite) on the focus ring's line until first focused, and a soft band of light that sweeps across the cover once when the grid comes
  into view (staggered 50 ms per tile, capped; none with Reduce motion). Not new after a month either way.
- **New episodes** (unwatched, arrived in a later scan, not yet focused): an amber *New* badge at the top right,
  with the other state: "+2" on a show's cover and on a season's tab (two new episodes in it; the tab's chip sits
  before the count), "New" on an episode tile or a film. A show's cover has no count of watched episodes: a
  series under way shows the progress bar along the bottom (episodes watched of all), while a season's tab
  counts them ("3/10"). Each new
  episode stops counting when it is focused in the strip, watched, or a month old, so "+2" becomes "+1", then
  goes. Focusing the cover only clears the outline above, not the count, so a scroll past it doesn't spend it.
- **Toggles** name the action while off and the state while on: Mark watched → Watched, Add to favorites →
  Favorite. In menus and hints, the action either way: Mark watched / Mark unwatched. Never "Toggle".
- **Resume** names where: "Resume from 29:33" for a film, "Resume S1:E2" or "Resume Part 2" when there's a
  strip. Going back to the start is always "Start over".
- **Dialogs:** the title is the question or what happened ("Remove “Gilda”?", "Couldn't play this file"); the
  confirming button repeats its verb ("Remove", "Delete permanently"); **Cancel** abandons a pending action,
  **Back** leaves an error or a page. No "Yes/No".
- **Toasts** state the result in the past or present, with the title in quotes: "“Gilda” removed from the
  library", "“Mirror” is now a series". Errors lead with what happened, then the likely cause or fix.
- **Hints** under the screen are one or two words per button (Open, Options, Back, Adjust for ◀▶, Change for A
  on a value), and match what the button does right now ("Mark unwatched" on a watched episode).

## Icons

`Icon.qml` draws every icon as a vector path (Qt Quick Shapes), from **Tabler Icons** (MIT,
`licenses/tabler-icons.txt`): 24×24 grid, 2 px stroke, round caps and joins; Play, Pause, Next episode and the
heart come from Tabler's filled set. A new icon is taken from Tabler first (paste its path data, drop the empty
`M0 0h24v24H0z` frame). The only ones of our own are Autoplay and Stop after this (an arrow that carries on, with
a play or stop mark), drawn on the same grid and stroke. Audio is Tabler's waveform. Text marks (★ rating, ♥ and
✓ in season tabs, ◀ ▶ on adjustable rows) are still font glyphs.

## Sound

Interface sounds are quiet confirmations, never decoration (`UiSounds`, Settings → Appearance → Interface
sounds). One sound per press, the most telling of what it did (toggle, remove… over a plain move); only in
answer to the user (a page loading stays quiet). Pages and menus/dialogs have their own open and close sounds,
which replace the click or B that caused them; in the player only while paused. Sounds are WAV files named by cue in `sounds/` (UI SFX "zen", CC0), so a set is swapped by replacing
files. A new interaction reuses an existing cue; a new cue needs a rank in `UiSounds.cpp`.

## Layout

- `Theme.px(v)` scales a 1280×800 design value to the screen (`min(width / 1280, height / 800)`, at least 0.6).
  All sizes go through it.
- `gutter` 48 px on the sides of every screen; `radius` 8 px for tiles, panels and buttons' corners.
- **Home grid** fills the width between the gutters: the column count keeps covers nearest 150 px, then
  whole-pixel cells stretch them slightly (under ±8%) so the columns end exactly at both gutters. Fractional
  cell widths make the grid drop a column; keep cells whole pixels.
- **Covers** are 2:3, backdrops and stills 16:9. Images are decoded at their displayed size
  (`sourceSize.width ≈ shown width × 1.15`); TMDB posters are fetched at w342, so covers stay sharp up to ~340 px.
- **Title page:** the cover is as tall as the info column beside it, so its top meets the logo and its bottom
  the buttons.
- **Artwork picker:** two titled rows that scroll sideways, Covers then Backdrops.

## Surfaces and states

- **Focus:** the focused item grows by about 16 px (whatever its size) and gets a 3 px `text`-coloured ring that
  sits *outside* the image (radius + 3). Outlines drawn on top of a square image show its corners past their
  rounded ones; keep rings and the accent "In use" outline outside.
- **Covers, stills and artwork thumbnails** have slightly rounded corners (`coverRadius`, 4 px, drawn with a
  mask by `RoundedImage`); their focus ring and hold outline sit 3 px outside at 7 px, so the curves are concentric.
  Every cover has a 1 px `hairline` (white at 12%) just inside its edge, so dark art doesn't melt into the
  dark background.
- **Pills** for tabs and selections: focused = `text` fill with dark text; selected while focus is elsewhere =
  `fillSelected` with `text`; hover = `fillControl`.
- **Glass bars** (`GlassPanel`): the Home category bar and the bottom hint strip while browsing. A blurred,
  tinted live copy of the grid scrolling under them (blur at half resolution, on a solid `bg` base, tint `bg` at
  62%). Content scrolls under them; margins keep the focused cover and the first and last rows clear.
- **Home's controls:** Search is a magnifier at the top left and Settings a gear at the top right, in the same
  corners on the hero screen and while browsing (where they ride in the category bar, flat and dim). On the hero
  screen they have a translucent dark fill (`panel` 45%) and a full-white icon, so they read over any artwork
  (nothing else up there to read them on, as for the notices under Search); the hint bar is centred between them (both widen
  when their key hints show). The categories stay a plain centred group. ◀ past the first category reaches Search, ▶ past the last
  reaches Settings; ▲ from the row reaches Search. Y (or typing) still opens Search on the hero screen, View opens
  Settings.
- **Hints** (button glyphs) stay hidden until they would help (two unhandled presses within 4 s), then fade in.
- **Badges** (`Badge`): one size and shape (22 px pill, 12 px semi-bold, even-width digits, 6 px from the edge)
  in four kinds. *Current* (accent, dark text): the one in use, e.g. Now on a chapter, In use on artwork.
  *New* (the same amber): what arrived since you last looked, see below; the word or the "+" says which of the
  two. *Favorite*: a red circle with a white ♥. *Neutral* (bg at 80%, hairline edge, white text): information,
  e.g. a show's watched of all, an image's size. Placement by meaning: state at the top right, the heart always in the
  very corner and other state to its left; facts at the bottom right; the progress bar along the bottom; the top
  left stays empty (posters often put their own title art there).
- **New titles** (arrived in a later scan, never focused; the Home grid only): a soft light outline (text at 40%,
  2 px, not the accent: a hint, quieter than a favourite) on the focus ring's line until first focused, and a soft band of light that sweeps across the cover once when the grid comes
  into view (staggered 50 ms per tile, capped; none with Reduce motion). Not new after a month either way.
- **New episodes** (unwatched, arrived in a later scan, not yet focused): the count says it, in the same place on
  every surface: a show's cover badge and a season tab's chip read "8+2" (8 unwatched you knew, 2 new; "+2" when
  all are new) in amber instead of the neutral count; an episode tile or a new film says "New" in the badge slot.
  Each new episode stops counting when it is focused in the strip, watched, or a month old, so "8+2" becomes
  "9", then "10" as you look at them. Focusing the cover only clears the outline above, not the count, so a
  scroll past it doesn't spend it.
- **Toggles** (Watched, Favorite on the title page): on = the label changes and the icon takes its colour
  (green ✓, red ♥, as on the covers); no accent ring, so amber stays for the main action.
- **Watched:** a dark layer over the art until focused (no badge; the grid's Show filter lists watched or not).
- **Shading over art** (`Scrim`): every fade from dark to clear eases in and out (smoothstep, 11 stops). A
  straight two-stop ramp changes at a constant rate and then stops where it meets solid or clear, and the eye
  sees that kink as a light band. Don't hand-write `GradientStop` ramps for shading; use `Scrim`.
- **Player cards** (Audio, Subtitles): a rounded card floating at the right, inset by the gutter, as tall as its
  content (at most ~70%), growing from the bottom-right buttons (scale 0.96 + fade). The video isn't dimmed, so
  subtitle size, position and colour changes show live; it stays clear of the bottom centre where subtitles sit.
- **Browse all** (the row's last tile) keeps the previous tile's backdrop, lightly dimmed (45%; the grid's is 88%), with
  "Browse all" and the library's counts above the row.
- **Player controls:** playback buttons on the left (play, ±10 s, chapters, next episode, then what happens after
  the episode); picture and sound on the right. The seek bar is white, the accent only while it's focused or
  hovered. While scrubbing, a small pill above the knob shows the target time with the jump beside it in a dimmer
  tone; with a mouse, hovering shows the time under the pointer. Focus alone shows no pill (the times are already
  above the bar). After a seek the bar holds the target until mpv reports it (at most 800 ms), so the knob never
  flicks back to the old spot. Volume shows a level bar that pops up above its button while focused (▲▼ change it, A mutes; the
  mouse can drag it), not a text tip.
- **Subtitles** (plain text, e.g. SRT): Noto Sans Medium from the runtime (SIL Open Font License; covers Latin,
  Cyrillic, Greek), size 44 at 720 lines, 2.2 outline softened by a 0.25 blur with a light shadow (offset 1), line spacing 3,
  48 above the bottom. Styled ASS subtitles keep their own fonts.
- **Up next** (player, during the credits): the next episode's still fills the card under a fade; "UP NEXT" in
  amber with the episode beside it in dim caps ("S1 · E51"; "Season 2" in amber when a new season starts), the
  title large. Next episode is the light "chosen" pill, not amber; with autoplay a thin accent line drains right
  along the card's bottom edge (masked to its corners) over the 15 s, stopping while paused.
- **Empty and error states** (`EmptyState`, `Illustration`): a spot illustration (line drawing in the icons' style,
  64-unit grid, one detail in the accent over a soft glow of it), a title, one sentence saying what to do, and at
  most two actions. Errors use the same calm layout with the detail in red, never a red screen. Say *why* it's
  empty: filters ("No favorites in Movies", Clear filters), an unplugged drive ("SanDisk isn't connected", not
  "empty"), no matches for a search, TMDB unreachable. Before playing, the file is checked: a missing drive or a
  moved file gets its own dialog (Try again / Rescan library) instead of a player that fails; a file that won't
  decode gets a card with Try again / Back that stays until you choose.
- **TV safe area** (Settings → Appearance; Auto = on when not on the Deck's own 1280×800 screen): text and
  controls keep Apple's tvOS margins, 80 pt from the sides and 60 pt from the top and bottom of a 1920×1080
  picture (scaled), for TVs that crop the edges. `Theme.gutter`, `edgeTop`, `safeX`, `safeY` carry it; backdrops,
  video and the frosted bars still reach the edges. The button-hint rows along the bottom are the exception: they
  stay 16 px from the edge, as on-demand help rather than content (a TV that crops its edges would hide them).
- **Pages without art** (Settings, Search, pickers) paint their own `bg`: a new page fades in over the old one,
  which must not show through and then vanish when the fade ends.
- **Settings** follows Plasma System Settings' structure in Kinazala's own look: categories with icons on the left
  (▲▼ choose, ▶ or A enter, L1/R1 from anywhere), the chosen one on the right as a centred form: labels
  right-aligned against a centre line, controls left-aligned after it, help text under the control, hairline
  dividers between rows. On/off is a switch (amber when on); a choice is ◀ value ▶; a value that opens an editor
  or a page ends in ›; a plain action is a button in the control column with no label. B goes back to the list,
  then out.

- **Descriptions** on the title page: films up to 4 lines, series always 3 (so moving between a series and its
  episodes never shifts the page). A cut one can be focused with ▲ from the buttons and expanded in place with A:
  only the text grows, downwards, to just above the hint bar (more scrolls with ▲▼), pushing the buttons and the
  episode strip below it; the cover, logo and meta line don't move or resize, also while it collapses (A, B or ▼).

## Motion

Motion explains what happened and where you are; it never makes you wait. With a controller you move fast, so
there are no scroll reveals, parallax or staggered grid entrances.

### Timing

| Duration | Use |
|---|---|
| 100–160 ms | Feedback: focus zoom (`Theme.anim` = 160), badge pop, exits |
| 180–300 ms | State changes: page fade, dialogs, side panels, toasts, hint fades |
| 380–500 ms | Layout and backdrop changes: Home scrolling to the grid, backdrop cross-fade |
| ~450 ms | The one signature entrance: the title page |

Exits are faster than entrances. Easing: `Easing.OutCubic` for routine movement, `Theme.enterEasing`
(`OutQuint`, close to `cubic-bezier(0.16, 1, 0.3, 1)`) for entrances. No bounce or elastic curves.

### Patterns

- **Home backdrop**: it changes once focus rests (180 ms), so stepping or holding the D-pad doesn't fade through
  every tile. Content that changes together runs on one timeline (`Theme.beatOut` 120, `beatIn` 300,
  `beatSettle` 650 ms): the old title text goes (beatOut), the new picture cross-fades in (beatIn) at 103%, 1.5%
  toward the side you moved to, and settles to rest (beatSettle) while the old picture eases 1% the other way; the
  new text rises in with it (beatIn). Moving back plays the same change in reverse. Focus feedback (the tile's zoom
  and ring) is not part of it: it answers the press at once. If the picture is slow to load, the text waits at
  most 300 ms. Reduce motion: a plain cross-fade, the text without the rise.
  *Tuning*: the beats in `qml/Theme.qml` set the whole sequence (keep beatSettle longer than beatIn, so the
  picture is still easing after it's fully in). In `qml/Hero.qml`: the rest delay is `swapTimer.interval`, the
  start size and shift are in `settleIn` and `onShownChanged`, and `arriveTimer` caps how long the text waits.
- **Title page entrance** (signature): the backdrop is already up, so only the info arrives: it rises 24 px
  while fading in (450 ms), the episodes 60 ms later. Going back is a quick fade.
- **Hold** (A, a mouse button or a finger, the same for all): the accent draws itself around the card on the
  focus ring's line, from the bottom-left corner up the left side and round, complete when the title menu opens
  (550 ms). It starts after 150 ms so a tap doesn't flash it; the card sinks slightly while held. Released early,
  it simply goes: the release is a tap and the title opens over it (or the press became a scroll). The same
  ring (`HoldRing`) runs round a Home category tab, where a hold opens Sort & filter for that category.
- **Tips** on icon buttons wait until focus or the pointer rests for 1.2 s (a remote moves slowly, and opening
  the player's controls focuses one); moving away hides them at once. Tips that carry a live value (volume)
  show as soon as you arrive.
- **Toggles:** badges pop in (scale 0.6 → 1, 150 ms) and fade out (100 ms); the Watched or
  Favorite button's icon pulses once.
- **Category and season changes:** the content slides out the way you went (120 / 100 ms) and the new set slides
  in (220 ms); tabs follow at once.
- **Dialogs:** the scrim fades in (180 ms) and the box settles from 96% (200 ms); closing is a 120 ms fade.
  Focus moves at once: input never waits for an animation.
- **Toasts** drop in 10 px from the top edge and fade out.
- **Loading / buffering:** the title's logo (or name) breathes in the middle of the screen (opacity 1 ↔ 0.25,
  1.4 s each way). It waits 0.6 s while a file opens and 1 s mid-playback (waiting for the cache, or a jump that hasn't
  landed yet: mpv's `seeking`), so short stalls and ordinary seeks never show it; over a
  stalled frame the picture dims behind it.

### Reduce motion

Settings → Reduce motion. Everything that travels (slides, pops, zooms, the title page rise) uses
`Theme.move(ms)`, which is 0 when reduced: the change happens in place. Fades, the hold bar and the loading
pulse stay, because they carry feedback. Every new animation that moves something uses `Theme.move()`.

### Cost

Animate opacity, scale and position only. Blur stays inside the glass bars (half resolution, live only while
shown); nothing blurs or filters full-screen layers while video plays.

## Checking a change

- Fullscreen at 1280×800 (`flatpak run org.kinazala.Kinazala --script "…; shot <file>"`), plus a TV size when
  layout changes.
- New colour pairs: compute the contrast ratio.
- `scripts/check.sh` before committing (qmllint must be clean).
