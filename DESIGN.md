# Design

The rules behind the interface. The values (colors, sizes, times) are in `qml/Theme.qml`.

## The idea

For a couch and a controller: large type, one clear focus, and a dark, neutral frame around the artwork, with one accent
the user chooses.

- **Browsing** (Home, title page, artwork): the art leads.
- **Operating** (Settings, panels, dialogs, player controls): easy to scan, with a clear focus.
- **Calm.** Daily actions get quiet feedback, rare moments may say more. Nothing blocks, everything can be dismissed at
  once.
- **Truthful.** Wording never claims more than the app knows.

## Priorities

When two clash, the higher one wins.

1. **Responsive.** Focus and selection answer within one frame, anything else within 100 ms. Slower work shows its
   likely result (mark watched, favorite), or a loading indicator when that can't be known. Never a half-ready
   screen: no empty boxes, no text that jumps in, no layout that moves. Prepare what the user is likely to reach next.
2. **Smooth.** Every frame on time: 16 ms on the Deck LCD, 11 ms on the OLED. Slow work runs off the UI thread, big jobs
   in small pieces, and they wait while a film plays.
3. **Light.** Few dependencies, little memory and disk, no work nobody sees. Preparing ahead means the next few items,
   not the library.

## Whole pixels

Everything at rest on screen has a whole number of pixels, at every screen and text size. Half pixels blur edges and
leave seams.

- Design at 1280x800, on a 2 px grid (2, 4, 6, 8 ...).
- `px()` and `fs()` round to whole pixels. `pad()`, `gap()`, `space()` and `even()` round to even ones, so half of them
  is whole too. Every size goes through one of these.
- Round what is computed: `Math.round((width - w) / 2)`.
- A focused item grows by whole pixels with `PixelScale`, never by a ratio. Short press and enter scales that end at 1
  are fine.
- Text is centered on its cap height with `CapText`.
- Video, artwork and the glass bars are exempt.

## Color

A near-black canvas, three text levels, one accent. No tints taken from artwork, no other brand colors.

| Token | For |
|---|---|
| `bg`, `surface`, `surfaceHi` | Canvas; panels and dialogs; raised parts and toasts |
| `text`, `textDim`, `textFaint` | Values and titles; descriptions; captions and section headers |
| `accent`, `accentText` | The main action, progress, selection, the rating; text on it |
| `danger`, `dangerFill` | Red text and icons; destructive buttons |
| `good` | Watched, a valid status |
| `fillSubtle`, `fillControl`, `fillSelected`, `fillStrong` | Quiet tiles; resting buttons; selected while focus is elsewhere; hovered buttons |
| `track`, `trackLit`, `trackOnArt` | Empty part of a bar; the selected chapter's piece; empty part over art |
| `glass`, `hairline`, `scrim` | Notices over art; thin borders; behind dialogs |

- Never write `Qt.rgba` in a screen.
- The accent is for the main button, progress, volume, "In use", "Now", "Up next", the count of unwatched episodes and
  the star. Not for metadata, setting values or paths.
- Contrast: 4.5:1 for text, 3:1 for large text, icons and controls. Compute it for a new pair. `textFaint` on
  `surfaceHi` is only for captions.
- Color is never the only signal: add text or a shape.
- Hover, a click's focus and a press are layers of the text color over the fill (`Theme.layered`), as in Material. Focus
  by keys is not a layer: it is the white pill or the row fill.
- High contrast changes the tokens, so a screen needs no code for it.

## Typography

Inter, embedded. Use a role (`Label { role: "body" }`), never a size of your own.

| Role | px on the Deck | Weight | For |
|---|---|---|---|
| `caption`, `caps` | 13 | Regular, SemiBold | Help lines, hints, badges; uppercase labels |
| `body` | 16 | Regular, SemiBold on controls | Buttons, rows, values, descriptions |
| `title` | 22 | SemiBold | Dialog and section titles |
| `page` | 32 | Bold | Page titles |
| `display` | 46 | Bold | Names without a logo, big digits |

- A state never changes the weight: the width would change and shift what is beside it.
- Interface size grows small text fully and big text less.
- Nothing is below 13 px. Descriptions run about 65 characters a line.
- Numbers that change or line up use `font.features: { "tnum": 1 }`.
- Long text ends in an ellipsis or wraps to a fixed number of lines.

### Space

Space follows the screen size fully, as text does. With the text size setting it grows in three steps:

| Function | For |
|---|---|
| `pad(v)` | Inside a control. Grows least |
| `gap(v)` | Between a title and its text, rows, cards |
| `space(v)` | Page gutters and dialog padding. Grows as much as the text |

`px()` is for what follows only the screen: covers, icons, bars. A control gets its height from its text (`controlH`,
`tabH`, `pillH`, `chipH`).

## Words

Plain, short US English in sentence case, no exclamation marks.

- **Buttons** start with a verb, two or three words, the same words everywhere. A label ends in an ellipsis only when it
  opens more choices.
- **Toggles** name the action while off and the state while on: Mark watched, then Watched. In menus and hints always
  the action. Never "Toggle".
- **One word per idea:** Identify and "matched"; "update your library" (not scan); titles, and "video" for a file;
  Series (not shows); drive (not disk); folder; "saved images" (not cache); sign in. Hide can be undone, Remove keeps
  the files, Delete removes them: the dialog says which.
- **Dialogs:** the title is the question or what happened, and the button repeats its verb. Cancel stops an action,
  Close ends a panel or an error, Back goes up a level. No Yes, No or bare OK.
- **Toasts** give the result, with the title in quotes. **Errors** say what happened, then the likely cause and what to
  do. Never show a system message as it is.
- **Hints** are one or two words for what the button does now.

## Icons

Tabler Icons (MIT) as vector paths in `Icon.qml`: 24x24 grid, 2 px stroke, round ends. For a new one, take Tabler's path
without the empty `M0 0h24v24H0z` frame. Only Autoplay and Stop are our own.

## Sound

Quiet confirmations, never decoration. Each cue is a file, `sounds/<cue>.wav`, so replacing files changes the sound set. The code is `src/UiSounds.cpp`. The
sounds are the zen pack of [UI SFX](https://github.com/romainsimon/uisfx) (CC0, `licenses/uisfx-audio-CC0.txt`).

- **One sound per press.** When a press raises several cues, only the one lowest in the table plays.
- **Only in answer to the user:** within 400 ms of a press, click or touch. Notices (a drive, a toast) play by
  themselves.
- **In the player only while paused.** Trailers are silent.
- **A held D-pad ticks once.**
- **Silent on purpose:** B itself, hover, scrolling, background work and the player's own actions.
- A new interaction reuses an existing cue.

The cues, from low to high rank:

| Cue | When |
|---|---|
| `edge` | A press that goes nowhere |
| `move` | The D-pad moves the focus |
| `activate` | A on a tile or button, X, Y, a click |
| `type` | Typing |
| `adjust` | Left or right on a value |
| `hold` | A hold opens its menu |
| `choose` | Picking one of a set, such as an audio track |
| `switch` | L1 or R1 changes the category or tab |
| `page-close`, `menu-close` | A page closes; a dialog, menu or panel closes |
| `page-open`, `menu-open` | A page opens; a dialog, menu or panel opens |
| `info` | A toast that comes by itself |
| `connect` | A drive is back |
| `toggle-off`, `toggle-on` | A switch, Watched or Favorite changes |
| `remove` | A title is removed or deleted |
| `disconnect` | A drive was removed |
| `success` | Identify matched a title |
| `warning` | Not used yet |
| `error` | An error dialog |

## Layout

- `gutter` is the side margin of every screen. Text and controls keep the TV safe area: 5% at the sides, 60 of 1080 at
  top and bottom. Backdrops, video and glass bars reach the edges.
- Covers are 2:3, backdrops and stills 16:9, decoded at the size they are shown.
- Home's grid ends exactly at both gutters. Its cells are whole pixels: a fraction drops a column.
- Pages without art paint their own `bg`.

## Surfaces and states

### Every input

- Controller, keyboard and mouse all work. What can be focused can be hovered and clicked, and the other way round.
- Design every state: rest, hover, focus, pressed, chosen, disabled. What is drawn for a focused control follows its
  `look`, never `activeFocus` alone.
- Hover goes through `app.hoverAt(item)`: a tap on the Deck leaves `containsMouse` stuck.
- Never lay an item with a `HoverHandler` over the page: it takes the hover from everything under it.
- Every control can be reached with the D-pad from every other, both ways. `FocusGroup` finds the nearest one by
  position. It remembers its last control (`restore`), and can name where it is entered (`entry`) and left (`upExit` and
  the others).

### Focus

| Part | Focused |
|---|---|
| Covers, stills, tiles | Grow by about 16 px, with a 3 px `text` ring outside |
| List rows | `fillRow`, and `ringRow` with High contrast. The help text steps up to `textDim` |
| Tabs, buttons, keys | `text` fill with `bg` content |
| Text field | A step lighter while the keys are hidden, with an accent caret |
| Seek bar | Turns to the accent |

- After a click or tap the full focus look gives way to a faint fill, until the next key.
- Watched titles have a dark layer over the art until focused, no badge.

### Badges

`Badge` has one shape and four kinds: current (accent), new (amber), favorite (a heart), neutral (information). State
goes at the top right with the heart in the corner, facts at the bottom right. The top left stays empty: posters often
have their title there.

### Progress on a picture

Always `EdgeProgress`, flush with the bottom edge.

### Controls

- **Settings rows:** label and help at the left, control at the right. On and off is a switch, a named choice a
  `Select`, a number a `Stepper`. A value that opens a page ends in a chevron. A changed setting names its default at
  the end of its help line. A plain action is a plain row.
- **Player cards** (Audio, Subtitles) sit at the right and grow from their button. The video isn't dimmed, so changes
  show at once.
- **Seek bar:** white, the accent when focused, one piece per chapter.
- **Empty and error states** (`EmptyState`): a line drawing, a title, one sentence that says why and what to do, at most
  two actions. An error has its detail in red, never a red screen.
- **Shading over art** uses `Scrim`: a straight gradient shows a light band.
- **Title page:** films show up to 4 lines of description, series always 3, so moving between episodes never shifts the
  page.

## Motion

Motion explains what happened. It never makes you wait. No parallax, no staggered entrances, no bounce.

- Every duration comes from `Theme.dur`, named by what it is for. Leaving is faster than arriving.
- Animate only opacity, scale and position. Blur stays in the glass bars.
- **Reduce motion** stops what travels (`Theme.move()`). Fades, the hold ring and the loading pulse stay.
- **Home's backdrop** changes once the focus rests, so holding the D-pad doesn't fade through every title.
- **Hold:** a ring is drawn round the item until its menu opens. It covers the focus ring fully.
- **Loading:** the title's logo breathes mid-screen, after 0.6 s while a file opens and 1 s during playback. Short
  stalls show nothing.

## Deliberate choices

Calls the maintainer made. Don't change one without asking. A later call replaces the line.

### Sizes

- **A 4K TV looks like a 1080p TV**, only sharper. It never shows more.
- **Space grows evenly with the screen**, with no extra room on a TV, for simplicity.

### Pictures

- **A missing picture has a stand-in:** the cover for the backdrop and the other way round, blurred. With neither, a
  frame of the video (a show: of its first episode). A picture that won't load falls through the same way. Nothing says
  it is a stand-in. While a frame is made, the backdrop is plain dark.
- **The dot screen** is only for the app's own empty state and files no frame can be taken from.
- **None means the plain placeholder**, never a stand-in.
- **A show's page keeps the show's backdrop** whichever episode is focused: a still is soft and may give the episode
  away.
- **The app opens on finished pictures:** the window waits up to 0.4 s for them.
- **A picture seen once shows at once after that** (`ArtKeeper`, up to 256 MB).
- **A new size of the same picture** keeps the old one until it is ready, so a resize never flashes.
- **A picture that won't load** shows a small dimmed picture icon, so the failure is clear.
- **Artwork is fetched when it is shown**, except for the featured row, which is fetched ahead.
- **The focus ring reaches 1 px under the cover's edge**, or a dark line shows between them.

### Artwork page

- **No badges on the pictures.** Two lines under each: the size, then "Your file" or "From folder", and "In use".
- **None is always first**, then "Choose a file". The app keeps its own copy of a chosen file.
- **Use default** shows only when there is something to go back to.
- **An episode's still** is changed the same way. Season covers can't be changed yet.
- **A failure is a toast**, not text on the page.

### TMDB and identifying

- **TMDB is asked only when needed:** to match a title, and when its page opens and its details are older than 30 days
  (7 for a show still airing).
- **"Keep as a plain video"** is on the Identify page, quiet: a wrong match is rare. Rescans leave such a file alone.
- **A folder called "Movies" or "TV Shows"** breaks a tie between movie and episode, nothing more.
- **Ids in file names (`{tmdb-949}`) are not read.**
- **A file nothing identified plays straight away from Other.** An identified title keeps its page there.
- **Identify** has two panels: the title and its original names, and the results.

### Films in parts

- **They play as one movie**, with the parts as chapters. Discs can't be joined and keep a tile per part.
- **The page doesn't say it is in parts.**
- **Audio and subtitles stay the same in every part**, by language and title.
- **A switch in Experiments**, on by default.

### Copies of a movie

- **Files with the same TMDB match are one movie**, with a tile for each, the best quality first. Without a match they
  stay apart.
- **A tile shows a frame of its file**, its quality and size, then the length and the cut. Not the drive. It shimmers
  until the frame is there.
- **Each file has its own progress.** Play follows the file played last, else the best. Finishing any of them marks the
  movie watched.
- **Watched, favorite, category and artwork are the movie's.**
- **Deleting asks which version.**
- **A switch in Experiments**, on by default.

### Deleting

- **The folder goes only when everything in it is the title's own**, else only the title's files.
- **The question turns into a progress bar** with the number of files when it takes longer than 0.4 s. Hide takes the
  title out of the library at once, and it comes back if deleting fails.
- **Closing the app stops deleting.** The files that are left show again at the next start.

### Skip intro

- **Found by sound when the file has no named chapters**, by comparing neighboring episodes when one is played, not for
  the whole library.
- **The button looks like Home's menu button**, stays at the bottom right, has no icon and takes the focus when
  it appears.
- **An intro found in only one other episode is never skipped by itself**, and such credits don't move Up next.
- **The found intro and credits cut the seek bar** as chapters do.
- **A switch in Experiments**, on by default, until it has proven itself.

### Player

- **Fit and Fill only**, on a button that switches at once. Nothing distorts the picture. Fill also leaves out black
  borders. Remembered per movie and per series.
- **Framing, episode and volume buttons at the left**, Subtitles and Audio at the right.
- **A file with one audio track shows only its name.**
- **Resuming goes back 3 seconds.**
- **"Are you still watching?"** comes after 3 episodes without input, on the Up next card. The next one waits for an
  answer.
- **The TV turning off pauses the video**, and it stays paused.
- **The back arrow stays** for touch and mouse.
- **A long seek shows a small picture of the scene** on the bar: after 1 second and more than 2 minutes away, so never on
  a quick rewind. It then slows down to 5 minutes of film a second. No button and no setting.
- **Letting go of a seek jumps at once.** A step that waits for A was tried and dropped.
- **One can turn round in the middle of a seek.** The picture stays, also for a moment after letting go, so nobody waits
  for it twice. A tap takes it away.
- **Media keys, the desktop's panel and KDE Connect** control a film or trailer. Vaata is there only while one plays, so
  the keys go to a music player the rest of the time.

### Trailers

- **YouTube first, Vimeo when there is no other.** Vimeo often refuses the app, and it doesn't pose as a browser. A
  trailer that can't play says why.
- **No JavaScript runtime or browser engine** as long as yt-dlp works without one.
- **Subtitles and quality are what the site offers**, without machine translations. A choice lasts for that trailer.

### Subtitles

- **A download shows a small spinner on its row**, no text. Searching says so.
- **Downloads never replace a file:** the next one is "Movie.en.2.srt".
- **OpenSubtitles needs only the API key.** The account stays in Settings.

### Home and library

- **Movies, Series and Other are each a full home** with only their own titles: a featured row, tabs and a grid. The app
  starts in the one used last, and each remembers its tab.
- **A hidden menu at the left** leads to Search, the sections and Settings. There is no Home entry, and a section
  without titles is left out. View, the menu button and a new press of Left at the left edge open it, but not a held
  Left.
- **Rows of the menu look like those of Settings,** on the color of the dialogs. The section you are in has a white name
  and an icon in the accent color, not a dot. Counts are soft badges that turn solid on the focused row.
- **A new section arrives with a short step** up or down, in the order of the menu: the title, the row and the tabs move,
  the backdrop only fades.
- **The menu button is an icon** at the top left. The section's name shows when it is focused or hovered.
- **All always shows everything.** Only its order can change.
- **The other tabs are the user's own:** filters with a name, to add, change, move and remove. Favorites, Unwatched and
  Under 90 min are there at the start and can be removed. Removing asks nothing.
- **Favorites shows only while there are favorites**, and has no hearts.
- **The app calls the user's own tabs collections.** The button for a new one is a stack with a plus, not a plain
  plus, which browsers use for an empty tab. Its name shows when it is focused or hovered, and moves no tab.
- **The button for a new collection is always at the top right**, across from the menu button, and dim until it is
  focused. It shows only with the grid, not on the featured row.
- **New collection** suggests filters that find something, and ends in "Choose filters yourself".
- **Edit collection, Sort and New collection** don't name the section: you open them inside it.
- **A tab's name shows as it is written**, not in capitals.
- **Tabs that don't fit scroll and fade at the edges**, the chosen one always in view. The names and key hints
  beside the tabs keep their room, also when the tabs could use it.
- **Genre and Decade take several picks.** Genres are listed A to Z, decades newest first.
- **A filter or sort adds and removes titles** without rebuilding the grid, and starts from the first title. A library
  change keeps the place.
- **No "Open details" in the title menu:** A already opens the page.
- **A new title has a soft light outline** until it is focused or hovered. Opening it isn't needed.
- **"Remove from featured"** takes a title out of the row until it is played again.
- **A show not watched for half a year leaves next up**, until a new episode comes.
- **Notices fold into a stack.** First what asks for an action: a drive, the TMDB key, a new version. Then the status.
- **A missing TMDB key is a notice.**
- **Covers per row** goes from 5 to 9 and follows the screen, not the text size. A count that doesn't fit is held back.
- **Titles under covers** switches without animation.
- **A season tab shows only the number of episodes.** The chip turns to the accent with new ones: the episodes
  themselves say "New".
- **Search's header is frosted**, and its filters are tabs with counts. Recent searches end in Clear, as the TV is
  shared.

### Focus and controls

- **The D-pad finds controls by position**, not wired one by one.
- **In a panel or page with a title, the text of the rows lines up with the title.** The fill of a row reaches past it.
- **Button focus is color only**, no growing. **Row focus is a fill**, not a ring or a white bar.
- **One Button, three tones** (neutral, accent, danger), filled or quiet. Checked is a tint of the tone. Watched and
  Favorite show "on" with the icon alone.
- **All controls share one state logic**, `Pressable`. Simple tiles share only `TapArea`.
- **Tabs are one control**, and the selection follows the focus.
- **Things that move use a calm spring**, so a second press bends the motion. Only small dips may bounce.
- **Focus changes are quick** (90 ms), so a held D-pad never runs ahead of the highlight.
- **An arrow press always shows the focused tile.** Scrolling alone never moves the focus. Touchpad scrolling glides.
- **Space works like A and Enter.** In the player it plays or pauses only when the seek bar has the focus or the
  controls are hidden.
- **Back comes first in a row of buttons**, then the main action, which has the focus.
- **Desktop use keeps the TV look**, on Qt Quick Controls' behavior.
- **Text fields take the mouse:** caret, selection, copy and paste.

### Settings

- **Left and right change a value.** Left on the first one, or on a row without one, goes back to the categories. Values
  don't wrap.
- **A click selects the row**, and its control changes the value.
- **Plain actions are plain rows** (on trial), except a folder's red trash button. Left past the first folder type
  reaches it.
- **Rows are compact on the Deck** and roomier on Desk and Couch, whatever the resolution.
- **Named choices pop out in a list** under their pill, not in a dialog. It shows 6 rows and scrolls, but never for a
  single row more.
- **Use defaults** shows only when something differs, and asks first.
- **Viewing distance** (Auto, Close, Desk, Couch) sets the base of the interface size, the safe area and the volume
  button. Auto reads the display connectors, not the resolution, and never gives Desk.
- **Experiments** holds switches to try, and is hidden when empty.
- **Screensaver:** one setting for on and delay, 5 minutes by default. Only backdrops. The input that ends it does
  nothing else.
- **High contrast** is off by default. **Fullscreen** is hidden in Gaming Mode.
- **Developer mode** is hidden: tap the version in About seven times.
- **About** shows versions. Licenses and credits open in a dialog.

### Dialogs

- **One layout** (`Dialog`): art, title, text, content, actions. Two actions sit side by side with the main one at the
  right, more are stacked with it on top. The focus starts on the first safe one.
- **A dialog that leads to another keeps its backdrop.**
- **A path is plain faint text**, not on a tile.
- **B on Home asks before quitting** by default.
- **A toast is narrow**, for easy reading and so it never covers the buttons at the top. A long title in it is cut to
  keep one line. A message without a title wraps.

### Hints

- **For keys always, for the mouse only over an item with a hold action**, and after the pointer rests. Right-click is
  Back.
- **White labels**, light keys with dark text, "Hold" a notch softer.
- **An open dialog or menu hides the hints of the page behind it** and shows only its own. The menu shows the key of
  Search only with them.
- **The hint bar keeps its height** when hidden, so pages never move.
- **The menu's hints sit at the height of the grid's**, so they don't jump when it opens.

### Keyboard and text fields

- **A to Z, seven to a row, digits on top**, no done key. Paste shows only when there is text to paste.
- **The keyboard and Clear buttons are inside the field.** Every field looks the same.

### First setup

- **A wizard, one question a screen:** where you watch, folders, TMDB key, OpenSubtitles key, updates. It doesn't name
  the app.
- **"Where will you watch?" is three cards**, with "Detected" on the guess.
- **Focus and choice share one look:** plain white. A ticked folder shows it by its checkbox.
- **Keys come from a phone first**, typing is the other way. In Settings the same dialog has "Use my phone".
- **The phone page always uses port 27480** (the next two when taken), so a firewall can allow it once. The app doesn't
  read the firewall's rules, and no server on the internet is in between.
- **The phone page has no JavaScript**, names Vaata and says where to get a key.
- **A refused new key keeps the old one.**
- **B in the file browser goes back the way you came.**
- **It opens only on a fresh install.** "Run setup again" never removes a folder or a key.

### Updates

- **Downloads are on GitHub Releases, updates on GitHub Pages**, not on Flathub.
- **Nothing installs until Update is pressed.** A new version is a notice on Home.
- **Allowing updates is a step of setup**, left out in Gaming Mode, which can't show the system's question.
- **No restart after an update**, only "Close Vaata" or "Later": a restart left a black screen in Gaming Mode.
- **Everyone gets the alphas until 1.0.0**, then only stable versions.

### Project

- **The name is Vaata.** The icon is the wordmark, and below 32 px a play triangle that is also a V.
- **Steam artwork is drawn by hand** (`steam/assets/`).
- **Opening the app again brings its window to the front.**
- **Keys are kept in the settings file**, readable only by its owner, not in the keychain, which can ask for a password.
- **Network shares** are mounted by the system.
- **Technical names stay** where a row states a measurement (Bitrate, Track). HDMI-CEC has a plain explanation beside
  it.
- **Descriptions never name the app.**
- **Qt stays on 6.11**, as the KDE runtime has it.
- **The README has no banner**, and its Usage names only the TMDB key about the first start.
- **This file holds design only**, no walkthroughs.

## Checking a change

- Fullscreen at 1280x800, and at a TV size with larger text. A desktop window hides problems.
- Edges: no soft borders, seams or text off center.
- Every control with the D-pad and with the mouse.
