# Kinazala design

Values live in `qml/Theme.qml`. This file gives the roles and rules behind them. Update both together.

## The idea

A ten-foot, controller-first library on a dark frame. Artwork carries the colour; the interface stays neutral
around it, with one accent the user chooses.

- **Browsing** (Home, title page, artwork): the art leads. Backdrops fill the screen, covers are the content.
- **Operating** (Settings, side panels, dialogs, player controls): scanability and clear focus come first.

Reference points: Steam's Big Picture and Steam Deck library (glass bars, pill tabs, controller hints). Not a copy.

## Character

Calm and confident, like a good home cinema. The app knows what you watched, what's next and when you'll finish.

- **Proportional.** Daily actions (opening, favoriting, marking watched) get quiet, certain feedback. Rare moments
  (a season or show finished, the first scan, a drive coming back) may say a little more.
- **Never in the way.** No sound over a playing film. Nothing blocks or delays, and everything can be dismissed
  at once. It must still feel right the hundredth time.
- **Truthful.** Wording never claims more than the app knows.
- **Own materials.** The show's logo and backdrop, the aurora, the accent, short plain sentences. No whimsy, no
  exclamation marks.

Current moments:

- **End of a season:** the Up next card reads "That's Season 1 · Up next"; autoplay continues.
- **End of a show:** the last frame dims under the logo and "That's the last episode."; back to the show after a
  few seconds, or at once with A or B.
- **Empty library:** the aurora behind "Your library is empty"; the folder picker lists SD cards and USB drives first.
- **First scan done:** "Your library is ready: 31 movies, 1 series".
- **Working:** "Getting artwork and details · 12 left". Counts titles, not requests.
- **Drive back:** "SanDisk is back: 33 titles, with your progress".
- **Errors:** lead with what happened, then the likely cause.

## Sizing

Designed for the Steam Deck (1280×800, 7"), scaled by `Theme.px()` for TVs (type and space have their own rules, see
Typography). Check every change fullscreen at
1280×800. A desktop window (1280×722) hides problems.

## Colour

### Strategy

A near-black canvas, three text levels, one accent. The accent marks what you act on and where things stand:
actions, progress, selection, the rating. If everything is accent, nothing is. No tints taken from artwork, no
extra brand colours.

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
| `glass` | `surfaceHi` 0.78 | Notices over artwork (Home, top left) |
| `hairline` | 0.12 | Thin borders on dark panels |

### Where the accent goes

- **Yes:** the primary button (Play, Resume), progress and volume bars, the seek offset while scrubbing, "In use",
  "Now" and "Up next" labels, the unwatched-episode count, the keyboard's Results key, the ★ rating.
- **No:** metadata lines (`text`, with only the rating in accent: `Theme.metaLine()`), setting values, paths.

### Contrast

Checked with computed ratios: 4.5:1 for text, 3:1 for large text (≥ 18.7 px bold), icons, controls and focus rings.

| Pair | Ratio |
|---|---|
| `text` / `textDim` / `textFaint` on `bg` | 17.6 / 8.5 / 5.4 |
| `textFaint` on `surface` / `surfaceHi` | 4.8 / 4.1 (captions on raised surfaces only) |
| `accentText` (dark) on the six accents | 5.9 to 9.8 |
| White on `dangerFill` | 4.9 |
| Count on the focused tab pill (black 60%) | 5.5 |

- `accentText` picks dark or white, whichever contrasts more (`Theme.contrast()`). A new accent needs no case.
- A fill and a text colour are separate tokens when one value can't pass both (`danger` / `dangerFill`).
- Colour is never the only signal: badges carry text or a shape (✓, ♥, "In use"), destructive buttons a label.

## Typography

### Family and weights

Inter, embedded (`fonts/`, loaded in `main.cpp`) and set as the application font. No text item sets its own family.

- **Bold:** page titles and display text.
- **SemiBold** (`Font.DemiBold`): titles, buttons, setting values, labels, badges, tabs.
- **Regular:** body and secondary text.
- **Medium:** the application font when text size is Large or Larger (or Auto on a TV), so unweighted text reads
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

### Text size and big screens

A font size is `Theme.fs(v, share)`, never `px()` directly: `round(px(v) × textScale^share)`. Settings → Appearance → Text
size: Default 1.0, Large 1.1, Larger 1.2; Auto is Large off the Deck's own screen (the TV safe-area test) and Default on
the Deck. A role takes a share of the text size: caption and body all of it (share 1, read from a distance), titles
0.75, page and display 0.5 (already big).

| | Deck | 1080p, Large | 4K, Large |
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
| `space(v)` | 1.0 | Page gutters, dialog padding (`Modal.inset`), hero margins. As much as the type. |

- Values are written on a **2 px grid** (2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 40, 48 …), never 3 or 9, and come
  out as **whole, even pixels** (`Theme.even`), so halves (centring) stay whole.
- Controls get their height from text: `Theme.controlH` = a line of body text + 2 × `pad(12)` (44 px on the Deck, 58 at
  1080p Large). Tabs are `tabH`, notice pills `pillH`, badges and count chips `chipH`. A row is its text plus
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
- **Toggles** name the action while off and the state while on: Mark watched → Watched; Add to favorites →
  Favorite. In menus and hints, the action either way: Mark watched / Mark unwatched. Never "Toggle".
- **Resume** names where: "Resume from 29:33" for a film, "Resume S1:E2" or "Resume Part 2" in a strip. Going back
  to the start is always "Start over".
- **Dialogs:** the title is the question or what happened ("Remove “Gilda”?", "Couldn't play this file"). The
  confirm button repeats its verb ("Remove", "Delete permanently"). **Cancel** abandons a pending action; **Back**
  leaves an error or a page. No "Yes/No".
- **Toasts** state the result, title in quotes: "“Gilda” removed from the library". Errors lead with what happened,
  then the likely cause or fix.
- **Hints** are one or two words per button (Open, Options, Back, Adjust, Change) and match what the button does
  now ("Mark unwatched" on a watched episode).

## Icons

`Icon.qml` draws icons as vector paths (Qt Quick Shapes) from **Tabler Icons** (MIT, `licenses/tabler-icons.txt`):
24×24 grid, 2 px stroke, round caps and joins. Play, Pause, Next episode and the heart come from Tabler's filled
set. For a new icon, take Tabler's path data and drop the empty `M0 0h24v24H0z` frame. Only Autoplay and Stop are
our own, on the same grid and stroke. Audio is Tabler's waveform. Text marks (★, ♥ and ✓ in season tabs, ◀ ▶ on
adjustable rows) stay font glyphs.

## Sound

Interface sounds are quiet confirmations, never decoration (`UiSounds`, Settings → Appearance → Interface sounds).

- One sound per press, the most telling one (toggle, remove over a plain move).
- Only in answer to the user. A page loading stays quiet.
- Pages, menus and dialogs have open and close sounds, which replace the click or B that caused them. In the
  player, only while paused.
- Sounds are WAV files named by cue in `sounds/` (UI SFX "zen", CC0). Swap a set by replacing the files.
- A new interaction reuses an existing cue. A new cue needs a rank in `UiSounds.cpp`.

## Layout

- `Theme.px(v)` scales a 1280×800 value by `min(width / 1280, height / 800)`, at least 0.6. Sizes go through it;
  spacing goes through `pad`, `gap` and `space` (Typography, Space).
- **Whole pixels only** for anything that rests on screen: no half-pixel sizes, borders or offsets, and no ratio
  `scale` on a focused or selected item (edges land between pixels and blur or leave seams). Round computed sizes and
  centring with `Math.round`; grow an item by whole pixels with `PixelScale`. Brief press and enter scales
  (`0.97`, `0.96`) are fine.
- `gutter` is `space(48)` on the sides of every screen (the TV safe area can make it larger). `radius` 8 px for tiles,
  panels and buttons.
- **Home grid** fills the width between the gutters. Covers stay nearest 150 px, then whole-pixel cells stretch them
  under ±8% so the columns end exactly at both gutters. Fractional cell widths drop a column.
- **Covers** are 2:3, backdrops and stills 16:9. Images decode at their shown size (`sourceSize.width` ≈ shown × 1.15).
  TMDB posters are fetched at w342, sharp up to ~340 px.
- **Title page:** the cover is as tall as the info column, so its top meets the logo and its bottom the buttons.
- **Artwork picker:** two titled rows that scroll sideways, Covers then Backdrops.

## Surfaces and states

### Focus and covers

- **Focus:** the focused item grows by about 16 px and gets a 3 px `text` ring outside the image (radius + 3).
  Outlines drawn on a square image show its corners past the rounded ones, so keep rings outside.
- **Covers, stills, thumbnails** have a 4 px radius (`coverRadius`, drawn by `RoundedImage`). Their focus ring and
  hold outline sit 3 px out at 7 px, so the curves are concentric. Every cover has a 1 px `hairline` just inside
  its edge, so dark art doesn't melt into the background.
- **Pills** (tabs, selections): focused = `text` fill with dark text; selected while focus is elsewhere =
  `fillSelected`; hover = `fillControl`.
- **Glass bars** (`GlassPanel`): the Home category bar and the hint strip while browsing. A blurred, tinted live
  copy of the grid (half resolution, `bg` base, tint `bg` at 62%). Margins keep the focused cover and the first
  and last rows clear of the bars.
- **Watched:** a dark layer over the art until focused. No badge.
- **Hints** (button glyphs) stay hidden until they would help (two unhandled presses within 4 s), then fade in.

### Home controls

- Search is a magnifier at the top left, Settings a gear at the top right. Same corners on the hero screen and
  while browsing, where they ride in the category bar, flat and dim.
- On the hero screen they have a translucent dark fill (`panel` 45%) and a full-white icon, so they read over any art.
- The hint bar sits centred between them. Both widen when their key hints show.
- The categories are a plain centred group. ◀ past the first category reaches Search; ▶ past the last reaches Settings.
- ▲ from the row reaches Search. Y (or typing) opens Search on the hero screen; View opens Settings.

### Badges

`Badge`: one size and shape (22 px pill, 12 px semi-bold, tabular figures, 6 px from the edge), four kinds.

- **Current** (accent, dark text): the one in use. "In use" on artwork.
- **New** (amber): arrived since you last looked. The word or the "+" says which kind of new.
- **Favorite:** red circle with a white ♥.
- **Neutral** (`bg` at 80%, hairline edge, white text): information. An image's size, a season's watched of all.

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

`EntryField` is the one place typed text shows: the keyboard button, the text and Clear, for the search box, Identify and the Settings editor (which has Cancel and Save buttons under its keyboard). The field spans exactly the keyboard's width, so its edges line up with the keys. Clear shows only while the field has text; the keyboard button and Clear are bare icons at rest (the keyboard's is accent while the keyboard is on), and the focused one fills white and names itself (no hover on the Deck). The focused field lifts a notch (no outline) and its caret takes the accent. The built-in keyboard (`OnScreenKeyboard`) is hidden by default and starts visible only when an HDMI-CEC adapter is open, because a TV remote has no other keyboard. The button turns it on or off until the app closes. A on the field opens Steam's keyboard when the app was started by Steam, and does nothing elsewhere. Focus stops, left to right: the keyboard button, the field, Clear. With the caret at either end of the text (where typing leaves it) ◀ ▶ leave the field, so no one steps through the text to reach a button. While the keys show, the field is no stop. The keys ⇧ ◀ ▶ Space ⌫ Paste carry Tabler icons (arrow-big-up, filled while shift is on; arrow-left and arrow-right; space; backspace; clipboard) at one size, 22 px, in the 2 px stroke the rest of the icons use, so their weight matches the letters; Paste has its name beside its icon. The keyboard runs A to Z, seven to a row (fewer D-pad moves than QWERTY), digits on top, and a typing row (⇧ ◀ ▶ , Space . Paste ⌫). Paste is there only while the clipboard has text. There is no done key: ☰ (or Enter after typing) does that, and on Identify the Search button. The Search page's filters (All, Movies, Series, Other) are tabs like Home's categories, each with the number of titles it finds for the text in a chip (none for an empty filter unless it is the selected one). Identify is two panels: on the left the title with Movie and Series beside it (what to search as), the file's and folder's names as plain text (A puts one in the field), the input, the keyboard, then full-width Search and “Use … as title” buttons; on the right the results (a cover, the title with its year, one line of rating, genres and director, and the overview). While TMDB is asked, a magnifier breathes in the results panel (the player's loading pulse); covers still loading show the artwork picker's shimmer, and the picture icon only for a missing or failed one. The director comes in a moment after the results: the first six rows ask for it with the search, the others when the focus reaches them.

### New titles and episodes

- **New titles** (arrived in a later scan, never focused; Home grid only): a soft light outline (text at 40%, 2 px,
  not the accent) on the focus ring's line until first focused. A soft band of light sweeps across the cover once
  when the grid comes into view (staggered 50 ms per tile, capped; none with Reduce motion). Both end after a month.
- **New episodes** (unwatched, arrived in a later scan, not yet focused):
  - A show's cover shows "+2" top right, in amber. It shows no watched count.
  - A series under way has a progress bar along the bottom (episodes watched of all).
  - A season's tab shows "+2" before its "3/10" chip. The Favorites tab shows a plain total.
  - An episode tile in the strip shows "New" top right. A new film in the grid has only the outline.
- Each new episode stops counting when focused in the strip, watched, or a month old. "+2" becomes "+1", then goes.
- Focusing the cover only clears its outline, not the count, so scrolling past it doesn't spend it.

### Controls and dialogs

- **Toggles** (Watched, Favorite on the title page): on = the label changes and the icon takes its colour (green ✓,
  red ♥); no accent ring, so amber stays for the main action.
- **Shading over art** (`Scrim`): fades from dark to clear ease in and out (smoothstep, 11 stops). A straight ramp
  shows a light band at its kink. Don't hand-write `GradientStop` ramps for shading.
- **Player cards** (Audio, Subtitles): a rounded card at the right, inset by the gutter, as tall as its content (at
  most ~70%), growing from the bottom-right button (scale 0.96 + fade). The video isn't dimmed, so changes show live.
- **Browse all** (the row's last tile) keeps the previous tile's backdrop, dimmed to 45% (the grid's is 88%).
- **Player controls:** playback on the left (play, ±10 s, chapters, next episode, what happens after the episode);
  picture and sound on the right. The seek bar is white, accent only while focused or hovered. While scrubbing, a
  pill above the knob shows the target time; focus alone shows none. After a seek the bar holds the target until mpv
  reports it (at most 800 ms), so the knob never flicks back. With chapters the bar is one piece per chapter, cut by a
  2 px gap at each chapter start, with square ends (no tick marks); a gap is left out where its piece would be under 8 px wide, so a
  very short chapter or very many never turn it into dust. The fill runs through the gaps. While a tile is selected in the
  chapter strip, its piece grows by 4 px and takes `trackLit`. The strip's playing chapter shows its progress with
  `EdgeProgress`, with no "Now" badge: the bar marks it.
  Volume shows a level bar above its button while
  focused (▲▼ change, A mutes; a mouse can drag).
- **Subtitles** (plain text, e.g. SRT): DejaVu Sans by default (or Sans-serif, Inter, Serif, Monospace; Settings), size 44
  at 720 lines, 2.2 outline with a 0.25 blur and a light shadow, line spacing 3, 7% of the height above the bottom (a setting). Styled ASS
  subtitles keep their own fonts.
- **Up next** (during credits): the next episode's still under a fade. "UP NEXT" in amber with the episode in dim
  caps ("S1 · E51"; "Season 2" in amber when a season starts), the title large. Next episode is the light
  "chosen" pill, not amber. With autoplay, a thin accent line drains along the card's bottom over 15 s, stopping
  while paused.
- **Empty and error states** (`EmptyState`, `Illustration`): a spot illustration (line drawing, 64-unit grid, one
  detail in the accent over a soft glow), a title, one sentence saying what to do, at most two actions. Errors use
  the same layout with the detail in red, never a red screen. Say *why* it's empty: filters ("No favorites in
  Movies", Clear filters), an unplugged drive ("SanDisk isn't connected"), no search matches, TMDB unreachable.
  Before playing, the file is checked. A missing drive or moved file gets a dialog (Try again / Rescan library). A file
  that won't decode gets a card (Try again / Back) that stays until you choose.
- **TV safe area** (Settings → Appearance; Auto = on off the Deck's screen): text and controls keep tvOS margins,
  80 pt from the sides and 60 pt from top and bottom of a 1920×1080 picture (scaled). `Theme.gutter`, `edgeTop`,
  `safeX`, `safeY` carry it. Backdrops, video and frosted bars still reach the edges. Button-hint rows stay 16 px
  from the edge, as on-demand help.
- **Pages without art** (Settings, Search, pickers) paint their own `bg`. A new page fades in over the old one, and
  the old one must not show through when the fade ends.
- **Settings** has categories with icons on the left (▲▼ choose, ▶ or A enter, L1/R1 from anywhere) and the chosen
  one as a list on the right, flush left under its title: the label with its help text under it, the control on the
  right edge, hairline dividers. On/off is a switch (amber when on). A choice among at most 4 short options shows them
  all as a segmented control (the picked one lit); more options, or labels too wide for 380 px, keep ◀ value ▶. A
  value that opens an editor or page ends in ›. A setting that differs from its default says so at the end of its help
  line, in a dimmer tone: "… · Default: Auto" (no other mark; the row gives `defaultText` and `changed()`). A plain action is a button at the left. B goes back to the list,
  then out.
- **Metadata line** on the title page and the Home hero: parts are separated by a dot with three spaces on each side
  (`Theme.metaSep`), also inside a part that has dots of its own ("2010 · 2h 28m"). Under it, the label dim and the names in the text colour, who made it:
  "Directed by …" for a film, "Created by …" for a show (at most three names, then "+N"). It stays while moving through
  episodes, since it is the series' credit; a title without credits shows no line.
- **Descriptions** on the title page: films up to 4 lines, series always 3, so moving between a series and its
  episodes never shifts the page. A cut description is focused with ▲ from the buttons and expanded with A. Only the
  text grows, downwards, to just above the hint bar (more scrolls with ▲▼). The buttons and episode strip move down
  with it. The cover, logo and meta line stay put, also while collapsing (A, B or ▼).

## Motion

Motion explains what happened and where you are. It never makes you wait. No scroll reveals, parallax or
staggered entrances.

### Timing

| Duration | Use |
|---|---|
| 100–160 ms | Feedback: focus zoom (`Theme.anim` = 160), badge pop, exits |
| 180–300 ms | State changes: page fade, dialogs, side panels, toasts, hint fades |
| 380–500 ms | Layout and backdrop changes: Home to the grid, backdrop cross-fade |
| ~450 ms | The title page entrance |

Exits are faster than entrances. `Easing.OutCubic` for routine movement, `Theme.enterEasing` (OutQuint) for
entrances. No bounce or elastic curves.

### Patterns

- **Home backdrop** changes once focus rests (180 ms), so holding the D-pad doesn't fade through every tile. The
  title text and picture change on one timeline (`Theme.beatOut` 120, `beatIn` 300, `beatSettle` 650 ms): the old
  text goes, the new picture cross-fades in at 103% and settles, and the text rises with it. Focus feedback (zoom,
  ring) is not part of it. If the picture is slow, the text waits at most 300 ms. Reduce motion: a plain cross-fade.
  Tuning: beats in `Theme.qml`; keep `beatSettle` longer than `beatIn`. In `Hero.qml`: `swapTimer.interval`,
  `settleIn` and `onShownChanged`, `arriveTimer`.
- **Title page entrance:** the backdrop is up already, so only the info rises 24 px while fading in (450 ms). The
  episodes follow 60 ms later. Going back is a quick fade.
- **Hold** (A, mouse, finger): the accent draws round the card on the focus ring's line, from the bottom-left up the
  left side and round. It completes when the title menu opens (550 ms). It starts after 150 ms so a tap doesn't flash
  it, and the card sinks slightly. Released early, it goes. The same ring (`HoldRing`) runs round a Home category
  tab, where a hold opens Sort & filter.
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

## Checking a change

- Fullscreen at 1280×800 (`flatpak run org.kinazala.Kinazala --script "…; shot <file>"`), and a TV size when layout changes.
- New colour pairs: compute the contrast ratio.
- `scripts/check.sh` before committing. qmllint must be clean.
