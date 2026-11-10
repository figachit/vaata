# Kinazala

A minimal, controller-first movie and TV library for the Steam Deck's Gaming Mode.
Qt 6 / QML interface on top of **libmpv**, so every format mpv plays works,
with VAAPI hardware decoding on the Deck's GPU.

- Big Picture-style home: a full-screen backdrop of the selected title and one row with what you're
  watching (unfinished movies, the next episode of shows in progress) followed by recently added titles.
  Below it a category bar (All, Movies, Series, Other) and a poster grid; the bar sticks to the top while you scroll.
- Scans your folders. TV episodes are grouped into **Show → Season → Episode**
  (`S01E02`, `1x02`, `Season 1/03.mkv`, anime `- 03` and season-pack folders).
  A folder of numbered files (`001_Title.avi`, `02 - Title.mkv`) becomes one show with those episode numbers.
- Metadata from local Kodi `.nfo` / `poster.jpg` files first, then TMDB (optional free API key).
  **Identify…** fixes wrong matches or sets a title by hand. With TMDB, titles show their logo instead of
  their name (Settings → Title logos), backdrops come in full resolution on screens larger than 1280 px,
  and **Trailer** on a title page plays its YouTube trailer (through the bundled yt-dlp).
- Resume position, watched state (automatic at 90%), favorites, next-episode autoplay, skip intro. Leaving
  Kinazala mid-video (the Steam menu, another app) pauses it and plays on when you're back (Settings →
  Playback → Pause when away).
  Watch state follows files you move or rename; titles on an unplugged drive are hidden and come back
  with their state when it is plugged in again.
- Subtitles: embedded tracks and files next to the video are found automatically.
  The side panel opens beside the playing video; pick a track with A or a click. It also adjusts delay,
  size, line height (× the letter size, 1.40 by default), position, colour and background, and searches OpenSubtitles.com (optional API key).
- Audio panel: track choice, night mode (dynamic range compression), speed, audio delay.
- Input: Deck controls / any gamepad (SDL3), keyboard, and TV remotes over **HDMI-CEC**.

## Install

Kinazala is built and installed as a per-user **Flatpak** (`org.kinazala.Kinazala`), so it brings its own
libraries and never touches the read-only SteamOS system. Any Linux device with **Flatpak**, **git** and an
internet connection can build it; SteamOS already has all three, and other distributions can install Flatpak
from their package manager.

### Option 1: build on the device

```sh
git clone https://github.com/figachit/urban-octo-fiesta.git kinazala
cd kinazala
./build.sh install
```

`build.sh install` adds the Flathub remote, installs the build tool and the KDE 6.11 SDK/runtime, builds mpv and
its dependencies, then builds Kinazala and installs it for the current user.

- The first build takes about 15 minutes on a Steam Deck; later runs only rebuild Kinazala.
- It needs a few GB of disk space, mostly for the KDE SDK.
- The `https://` clone works while the repository is public; with an SSH key on your GitHub account use
  `git@github.com:figachit/urban-octo-fiesta.git`.

### Option 2: build once, install a single file elsewhere

On a device that has built it, run in the project folder:

```sh
./build.sh                  # writes kinazala.flatpak (or: ./build.sh ~/some/path.flatpak)
```

It prints the file's path, size, SHA-256 and the git version it was built from.

Copy `kinazala.flatpak` to the other device and install it:

```sh
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user kinazala.flatpak
```

This also downloads the KDE runtime (about 1 GB). A bundle only runs on the same CPU architecture it was built
on (x86_64 for the Steam Deck).

### After installing

- Run it with `flatpak run org.kinazala.Kinazala`, or from the application menu.
- Settings and the library database are per device. To carry them over, copy `~/.var/app/org.kinazala.Kinazala/`
  from the old device before the first start; library folder paths must exist on the new device.

### Add to Steam / Gaming Mode

1. In Desktop Mode open Steam → **Games → Add a Non-Steam Game to My Library…**, tick **Kinazala**, add it.
2. Launch it once from Steam (or, after installing or updating, start it from anywhere: the first start of each
   build looks for Steam shortcuts that run it). Kinazala copies its library artwork into Steam for that shortcut
   (capsule, wide capsule, hero and logo, with the logo placed at the bottom left of the hero). Steam shows
   it once its library refreshes, at the latest after restarting Steam. Artwork you already set yourself is kept.
3. Switch to Gaming Mode and launch it. The default **Gamepad** controller layout works as is.

The artwork lives in `steam/` (`grid-portrait.png` 600×900, `header.png` 920×430, `hero.png` 3840×1240,
`logo.png`, `icon.png`) and can also be set by hand (right-click the game → Properties → Set custom artwork).
`steam/generate.py` regenerates it.

## Controls

| Gamepad | Remote (CEC) | Keyboard | Browsing | Playing |
|---|---|---|---|---|
| A | OK | Enter | Open / select; **hold** on a title: title menu | Play / pause (or press the focused button) |
| B | Back / Exit | Esc | Back | Hide the controls; when hidden, stop and go back (position is saved) |
| D-pad / left stick | Arrows | Arrows | Move | ◀▶ tap: 10 s, hold: scrub (see below); ▲▼ show the controls |
| Y | Red / Subtitle | F1, S | Search; in the grid: Sort | Subtitle panel |
| X | Green | F2, A | In the grid: Filter; episodes: toggle watched | Audio panel |
| LB / RB | Channel − / + | PgUp / PgDn | Page / season | Previous / next chapter (or ±60 s) |
| LT / RT | Rewind / FF | — | — | Seek ±30 s |
| Start ☰ | Blue / Menu | Menu, F10 | Title menu on a poster | Show the controls |
| View ⧉ | Yellow | F3 | Settings (home) | — |
| — | Volume keys | + / −, M | — | Volume, mute |
| — | — | G | — | Go to time |

**Seeking.** A tap on ◀▶ jumps exactly 10 s (the jump happens when you let go). Holding ◀▶ for about half a
second moves a preview marker instead of the video: a bubble shows the target time and how far it is (+3:20);
the longer you hold, the faster it moves. Let go to jump there, or press B to cancel. For an exact time use **Go to time**: press A on (or click) the current time above the seek bar, or G on a
keyboard. ▲▼ change hours/minutes/seconds, ◀▶ pick the field, A jumps; on a keyboard just type the digits
(1-3-0-0 → 13:00). A on (or a click on) the time at the right switches between remaining and total.

**Home.** ◀▶ move along the row, ▼ goes to the categories and the grid (◀▶ or LB/RB switch category),
B or ▲ at the top returns to the row. The last tile of the row, *Browse all*, opens the grid too.
Search is at the top left and Settings at the top right, on the home screen and in the grid (◀ past the first
category reaches Search, ▶ past the last reaches Settings; ▲ from the row reaches Search). Y or typing opens
Search, View opens Settings.
*Other* lists titles from library folders whose type is set to **Other** in Settings (home videos, clips…).
Titles without artwork get an aurora backdrop in the colour of their title card.

**Sort & filter.** Each category tab shows how many titles it has. In the grid, **Y** (Sort) and **X** (Filter)
open a Sort & filter dialog; so does holding A on a category tab (or a long press on it).
Sort by name, year, recently added, unwatched first or runtime (and reverse it); **Show** all titles or only
unwatched, watched or favorites; filter by genre or decade. Settings are kept per category, and the tab counts
follow them. Favorites keep their place in the chosen order (a red heart marks them).

**Films in parts.** A film split over files (`CD1`/`CD2`, `Disc 2`, `Part 1`, or `Title - 1`/`- 2` in a dated
folder) is one title: its page lists the parts like episodes, Play continues with the part under way, and the
next part is offered when one ends. Parts that are different films (Kill Bill Vol. 1 and 2) stay separate.

**Identification.** A TMDB result is only taken when it clearly matches the file's title and year; otherwise
the title stays unidentified, under its cleaned file name, for you to **Identify**. Videos that aren't named
like a film (no year, no release tags, e.g. `VID_20230514.mp4`) go under **Other**. If something was read as a
series but is a movie, Identify it with **Search as: Movie**, or Move to category → Movies; its files become
movies and stay so on rescans.

**Downloaded data.** Details and artwork are fetched once and kept: details in the library database, artwork in
the app's cache. While idle and online, a few titles at a time are checked against TMDB again (every 30 days, every 7
for a show still airing); a new image is downloaded only when TMDB's changed, and anything you chose (identification,
artwork, a name you typed) or an `.nfo` provides stays. Artwork missing from the cache is fetched again by itself,
files no title uses are removed after a scan, and Settings → Metadata → **Storage** shows the cache's size, with
Clear cache.

**Episode pictures.** Episodes without a still from TMDB or a local thumb get a picture taken from the video:
three frames between 20% and 60% of the episode (past intros, before credits) are compared and the clearest,
most detailed one wins. This runs in the background, one file at a time, and pauses while a video plays.
On a show's page, the backdrop changes to the focused episode's picture as you move through the episodes.

**Title menu.** Hold A on any poster, press ☰, or long-press with the mouse or touchscreen. It has Play/Resume,
Start over, Open title page, Mark watched, Add to favorites, **Move to category** (Automatic, Movies, Series, Other),
**Hide**, **Change poster or backdrop**, Identify and **File info** (size, container, video, audio and subtitle
tracks; for a show, the episode Play would start). A title page's ⋯ button lists only what the page has no
button for.
The artwork page lists every poster and backdrop TMDB has for an identified title (textless, your metadata
language and English) with the one in use marked; A uses one, the *None* tile removes it (the title card or
aurora shows instead), X goes back to the default. Chosen artwork survives *Re-identify*. Hidden titles disappear from
home, the categories and search; **Settings → Hidden titles** lists them so you can unhide them.
**Remove from library…** (also in the title menu) takes a title out for good: its file or folder is skipped by
future scans, and **Settings → Removed titles** puts it back. *Delete files from disk…* deletes the video with its
subtitles and artwork (or the whole show folder, or a movie's own folder) after a second confirmation.

**Typing.** The on-screen keyboard has ◀ ▶ keys that move the cursor (typing and deleting happen there;
on a physical keyboard the arrow keys, Home, End and Delete do the same while you type), a **Paste** key
(Ctrl+V / Shift+Insert), and LB (or Ctrl+Backspace) deletes a whole word. To type with **Steam's keyboard** instead, press the ⌨ key or STEAM + X;
anything typed there goes straight in. Settings → **Text input → Steam keyboard** opens it automatically
whenever a search or text field is focused. With the search field empty, **Recent** lists the last searches
that led to a title (up to six); one press searches again.

**Identify.** The page lists the title's original file and folder names under *Original name*; pick one
to put it in the search box and search, then trim it with LB (delete word) if needed.

**Player controls.** The overlay's rows, moved between with ▲▼: the Back button and title at the top,
the current and remaining time, the seek bar (◀▶ seeks, A pauses), and the buttons. The playback buttons sit
in the middle around Play, small steps inside and big ones outside: back 30 s and forward 30 s (tap to jump,
hold A to scrub like on the seek bar), then the previous and next chapter, then the previous and next episode.
A button that doesn't apply leaves its place empty, so Play stays in the middle. At the left edge is *after this
episode* (play the next one or stop; episodes only); on the right are Volume, Subtitles and Audio.
For files with chapters, ▼ from the buttons (or the mouse wheel) slides the controls up to a row of chapter
tiles, each with a frame from the start of the chapter; A jumps there, ▲ goes back.

**Episodes.** On a show's page, hold A (or press ☰, or long-press) on an episode for Play/Resume,
Mark watched/unwatched and Add to favorites; X still toggles watched. Favorite episodes get their own
**Favorites** tab before the seasons.

**Look.** Settings → Appearance → **Text size** (Auto: larger on a TV, as read from across a room),
**Interface sounds** (Appearance; soft sounds for moving, choosing and notices; in the player only while paused; UI SFX "zen", CC0), **Subtitle font** (Noto Sans, Inter, DejaVu Sans or a serif), **size** and **line height** (Playback; size and line
height also in the player's Subtitles panel), **Volume button** in the player (Playback; Auto hides it on a TV, whose remote sets the volume), **TV safe area** (Auto: keeps text and buttons clear of edges a TV may crop) and **Accent color** (Amber,
Coral, Rose, Violet, Sky, Mint). Watched titles
and episodes are dimmed everywhere until focused.

**Up next.** When an episode's credits start (a chapter called Credits/Ending/…, otherwise the last few
percent of the episode), a card offers the next episode: A plays it now and the current one counts as watched,
B keeps watching the credits. With *after this episode: play the next* on, it starts by itself after 15 s. On the volume button ▲▼ change the volume
and A mutes; the mouse wheel changes the volume too.

**Subtitle and audio panels.** Moving through the list only highlights a track; A or a click
switches to it, and the panel stays open so you can see the result. B closes the panel.
In the subtitle panel LB/RB (or ▲ to the tab row, then ◀▶) switch between Tracks, Style and Online.

**Mouse and keyboard** work everywhere too:
- Click a poster, button, row or an on-screen hint (A Select, B Back…) to use it. Right-click (or the mouse's Back button) goes back.
- Adjustable rows show clickable ◀ ▶ arrows. In the player, move the mouse to show the controls,
  click the video to pause, double-click for fullscreen, click or drag the seek bar and use the wheel for volume.
- Start typing on the home screen to search. F11 toggles fullscreen, F10 opens Settings or the player controls,
  and Backspace goes back.
- Buttons can show the control that presses them, like prompts in games: Y on Search and Sort, View on Settings, L1/R1 at the ends
  of tab bars, X/Y/☰ on the on-screen keyboard's ⌫/Space/Done keys, A/B in Go to time, the Up next card and
  dialogs. They are extra help: they appear together with the hint bar when keys keep doing nothing, and hide
  while the mouse or touchscreen is in use. The glyphs follow the input used last: Steam Deck (A B X Y, L1 R1),
  Xbox, PlayStation (✕ ○ □ △), Nintendo, keyboard (Enter, Esc, F1, F2, F10, PgUp/PgDn) or TV remote (OK, Back,
  coloured keys).
- Button hints stay out of the way: they appear at the bottom for a few seconds when two presses in a row
  do nothing (so you can see which buttons work there). They switch between controller buttons and key
  names, depending on what you used last.

If one button press acts twice (a menu opens and closes again), Steam is sending keyboard keys
alongside the gamepad. Kinazala filters these duplicates, and switching the Steam Input layout to plain
*Gamepad* avoids them entirely.

Kinazala reads controllers only through the kernel's standard input devices (SDL's raw-HID drivers are off),
so it never reconfigures the Deck's built-in controller and Desktop Mode's trackpad mouse keeps working after it exits.

## Settings

Everything is set inside the app (Start/☰ on the home screen). The settings are:

- **Library folders**: add with the D-pad folder picker. SD cards and USB drives under `/run/media` are listed.
  Each folder is *Auto* (default), *Movies*, *TV shows* or *Other* (shown under the Other category).
- **TMDB API key**: free from themoviedb.org → Settings → API. You can also set the `KINAZALA_TMDB_KEY` environment variable.
  Keys are checked when entered (and when Settings opens): a green ✓ means the service accepted it, a red ✕ says why not.
  The OpenSubtitles key and login are checked the same way.
- **Matching** cleans release names first (BDRip, HDRip, WEB-DLRip, BluRay, x264, voice-over and language tags,
  file sizes, "_by.Group" credits, stray years) and, when TMDB finds nothing, tries in turn: the title without
  the year, bracketed alternate titles ("Noroi [Проклятие]"), the folder name, and transliterated Russian/Ukrainian
  titles converted back to Cyrillic ("Na pososhok" → "На посошок"). Of the results it prefers the one whose year matches.
- **Identify unmatched titles** looks up titles that found no match again; this also happens by itself when you
  add a working TMDB key. **Re-identify all titles** fetches metadata for the whole library again (titles you
  identified by hand keep their match). For a single title use *Identify…* in its title menu.
- **OpenSubtitles**: API key from opensubtitles.com/consumers; username/password are optional and raise the download limit.
- Preferred subtitle/audio languages (English by default for both), autoplay, skip intros, night mode, home sorting, HDMI-CEC.
- **Sort & filter** (per category): sort, genre, decade, hide watched, or fade watched titles instead.

## HDMI-CEC

Kinazala talks to `/dev/cec*` through the Linux kernel CEC framework. It works with USB adapters such as Pulse-Eight,
and with docks or monitors that expose CEC. It registers as a playback device, makes itself the active source,
and maps remote buttons to the controls above. Settings → *HDMI-CEC TV remote* shows whether an adapter was found.

## Development

```sh
# Build dependencies once (stops before the app module)
flatpak run org.flatpak.Builder --user --stop-at=kinazala --state-dir=$HOME/.cache/kinazala-fb build-dir org.kinazala.Kinazala.yml
# Iterate inside the SDK sandbox
flatpak build --filesystem=$PWD build-dir sh -c "cd $PWD && PKG_CONFIG_PATH=/app/lib/pkgconfig cmake --preset dev && cmake --build --preset dev && ctest --preset dev"
flatpak build --filesystem=$PWD --filesystem=home --socket=x11 --share=ipc --device=dri --socket=pulseaudio --share=network build-dir build/dev/kinazala --windowed
```

Git hooks: `pip install --user -r requirements-dev.txt && lefthook install` once per clone; commits then
format their C++ automatically and unformatted code can't be pushed.

Presets (`CMakePresets.json`, CMake 3.25+): `cmake --preset <name> && cmake --build --preset <name> && ctest --preset
<name>`, built in `build/<name>/`.
- `dev`: Debug, the everyday build. `ci`: the same with warnings as errors, like CI.
- `asan`: AddressSanitizer + UBSan (memory errors, undefined behavior).
- `tsan`: ThreadSanitizer (data races). Local only: Qt isn't built with it, so it can report false alarms inside Qt.
  Known ones are in `tests/sanitizers/tsan.supp`.
- `coverage`: then `scripts/check.sh coverage` writes `build/coverage/coverage.html` (gcovr is in `requirements-dev.txt`).
- `profile`: optimized with frame pointers, for `perf record -g build/profile/kinazala` + hotspot (CPU) or
  `heaptrack build/profile/kinazala` + heaptrack_gui (memory).
- `release`: optimized.
ccache and the mold linker are used when installed (`-DKINAZALA_FAST_TOOLS=OFF` turns that off).

Code checks (the same ones CI runs on every push): `scripts/check.sh` for everything, or `deps`, `format`, `fix`,
`tidy`, `clazy`, `qml`, `test`, `coverage`. C++ style is `.clang-format`, clang-tidy checks are `.clang-tidy`, qmllint settings
`.qmllint.ini`, clazy needs `clazy` installed. `tidy`, `clazy`, `qml` and `test` use `build/dev` (or set `BUILD=`).
Editors: clangd picks up `.clangd` (the `build/dev` compile database, clang-tidy and clang-format).

Developer flags: `--windowed`, `--add-folder <path>`, `--script "wait 2000; key Down; key Return; shot /tmp/a.png; quit"`.
Set `KINAZALA_MPV_DEBUG=1` for verbose mpv logs.

Layout: `src/core` (scanner, filename parser, NFO, TMDB, SQLite library), `src/player` (libmpv Qt Quick item),
`src/input` (SDL3 gamepad, HDMI-CEC, key injection), `src/subs` (OpenSubtitles), `qml/` (UI).
