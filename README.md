# Kinazala

**A controller-first movie and TV library for the Steam Deck's Gaming Mode.**

Qt 6 / QML interface on **libmpv**, so every format mpv plays works, with VAAPI hardware decoding on the Deck.

## Contents

- [Features](#features)
- [Install](#install)
- [Usage](#usage)
- [Controls](#controls)
- [Settings](#settings)
- [Network shares (SMB)](#network-shares-smb)
- [HDMI-CEC](#hdmi-cec)
- [Development](#development)
- [Caveats](#caveats)
- [Contributing](#contributing)
- [License](#license)

## Features

- **Home:** a full-screen backdrop of the selected title, then one row: unfinished movies and the next episode of
  shows in progress, then recently added titles. Below it, a category bar (All, Movies, Series, Other) and a poster
  grid. The bar sticks to the top while you scroll.
- **Scanning:** episodes group into **Show → Season → Episode** (`S01E02`, `1x02`, `Season 1/03.mkv`, anime
  `- 03`, season-pack folders). Numbered files (`001_Title.avi`, `02 - Title.mkv`) form one show.
- **Metadata:** local Kodi `.nfo` and `poster.jpg` first, then TMDB (optional free API key). **Identify…** fixes a
  wrong match or sets one by hand. With TMDB, titles show their logo when TMDB has one, backdrops are full
  resolution on screens larger than 1280 px, and **Trailer** plays the YouTube trailer through the bundled yt-dlp.
- **Playback:** resume position, watched state (automatic at 90%), favorites, next-episode autoplay, skip intro.
  Leaving mid-video (the Steam menu, another app) pauses it (Settings → Playback → Pause when away).
  Watch state follows moved or renamed files. Titles on an unplugged drive or an unmounted network share are hidden and return with their state.
- **Subtitles:** embedded tracks and files next to the video are found automatically. The side panel adjusts delay,
  size, line height (1.40 × the letter size by default), position, colour, background and ignore embedded styling (puts every line in your style and the usual place, instead of the
  file's own), and searches
  OpenSubtitles.com (optional API key).
- **Audio panel:** track, night mode (dynamic range compression), speed, audio delay.
- **Input:** Deck controls and any gamepad (SDL3), keyboard, and TV remotes over **HDMI-CEC**.

## Install

Kinazala is a per-user **Flatpak** (`org.kinazala.Kinazala`). It brings its own libraries and never touches the
read-only SteamOS system. Any Linux device with **Flatpak**, **git** and internet can build it.

### Build on the device

```sh
git clone https://github.com/figachit/urban-octo-fiesta.git kinazala
cd kinazala
./build.sh install
```

`build.sh install` adds the Flathub remote, installs the build tool and the KDE 6.11 SDK and runtime, builds mpv
and its dependencies, then builds Kinazala for the current user.

- The first build takes about 15 minutes on a Steam Deck. Later runs rebuild only Kinazala.
- It needs a few GB, mostly for the KDE SDK.
- With an SSH key on your GitHub account, clone `git@github.com:figachit/urban-octo-fiesta.git` instead.

### Build once, install elsewhere

```sh
./build.sh                  # writes kinazala.flatpak (or: ./build.sh ~/some/path.flatpak)
```

It prints the file's path, size, SHA-256 and git version. Copy the file to the other device:

```sh
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user kinazala.flatpak
```

This also downloads the KDE runtime (about 1 GB). A bundle runs only on the CPU architecture it was built on
(x86_64 for the Deck).

### After installing

- Start with `flatpak run org.kinazala.Kinazala`, or from the application menu.
- Settings and the library database are per device. To carry them over, copy `~/.var/app/org.kinazala.Kinazala/`
  before the first start. Library folder paths must exist on the new device.

### Add to Steam / Gaming Mode

1. In Desktop Mode, Steam → **Games → Add a Non-Steam Game to My Library…**, tick **Kinazala**.
2. Launch it once from Steam. Kinazala then copies its artwork into Steam for that shortcut (capsule, wide capsule,
   hero, logo at the bottom left of the hero). Steam shows it after its library refreshes. Artwork you set yourself
   is kept.
3. Switch to Gaming Mode and launch it. The default **Gamepad** layout works as is.

Artwork lives in `steam/` (`grid-portrait.png` 600×900, `header.png` 920×430, `hero.png` 3840×1240, `logo.png`,
`icon.png`). Set it by hand with right-click → Properties → Set custom artwork. `steam/generate.py` regenerates it.

## Usage

Start Kinazala from Steam in Gaming Mode, or with `flatpak run org.kinazala.Kinazala`. On the first start, open
Settings, add a library folder and enter a free TMDB API key. Kinazala then scans the folder, matches titles and
fetches posters. On Home, press A on a title to open it and A again to play. The sections below list every button
and setting.

## Controls

| Gamepad | Remote (CEC) | Keyboard | Browsing | Playing |
|---|---|---|---|---|
| A | OK | Enter | Open; **hold** on a title: title menu | Play / pause, or press the focused button |
| B | Back / Exit | Esc | Back | Hide the controls; when hidden, stop and go back (position saved) |
| D-pad / left stick | Arrows | Arrows | Move | ◀▶ tap: 10 s, hold: scrub; ▲▼ show the controls |
| Y | Red / Subtitle | F1, S | Search; in the grid: Sort | Subtitle panel |
| X | Green | F2, A | In the grid: Filter; episodes: toggle watched | Audio panel |
| LB / RB | Channel − / + | PgUp / PgDn | Page / season | Previous / next chapter (or ±60 s) |
| LT / RT | Rewind / FF | none | none | Seek ±30 s |
| Start ☰ | Blue / Menu | Menu, F10 | Title menu on a poster | Show the controls |
| View ⧉ | Yellow | F3 | Settings (home) | none |
| none | Volume keys | + / −, M | none | Volume, mute |
| none | none | G | none | Go to time |

**Seeking.** A tap on ◀▶ jumps 10 s when you let go. Holding ◀▶ for about half a second moves a preview marker
instead, with a bubble showing the target and the offset (+3:20). The longer you hold, the faster it moves. Let go
to jump, or press B to cancel.

**Go to time.** Press A on the current time above the seek bar, or G on a keyboard. ▲▼ change hours and minutes,
◀▶ pick the field, A jumps. On a keyboard, type the digits (1-3-0-0 → 13:00). A on the time at the right switches
between remaining and total.

**Home.** ◀▶ move along the row. ▼ goes to the categories and the grid (◀▶ or LB/RB switch category). B or ▲ at
the top returns to the row. *Browse all*, the row's last tile, opens the grid. Search is at the top left and
Settings at the top right, on the home screen and in the grid. ◀ past the first category reaches Search, ▶ past
the last reaches Settings, and ▲ from the row reaches Search. Y or typing opens Search, View opens Settings.
*Other* lists titles from folders set to **Other** in Settings. Titles without artwork get an aurora backdrop in
their title card's colour.

**Sort & filter.** Each category tab shows its title count. In the grid, **Y** (Sort) and **X** (Filter) open the
dialog, and so does holding A on a category tab. Sort by name, year, recently added, unwatched first or runtime,
and reverse it. **Show** all, unwatched, watched or favorites. Filter by genre or decade. Settings are kept per
category, and the tab counts follow them. Favorites keep their place in the chosen order (a red heart marks them).

**Films in parts.** A film split over files (`CD1`/`CD2`, `Disc 2`, `Part 1`, or `Title - 1`/`- 2` in a dated
folder) is one title. Its page lists the parts like episodes, Play continues with the part under way, and the next
part is offered when one ends. Different films (Kill Bill Vol. 1 and 2) stay separate.

**Identification.** A TMDB result is taken only when it clearly matches the title and year. Otherwise the title
stays unidentified under its cleaned file name, for you to **Identify**. Videos with no year or release tags
(`VID_20230514.mp4`) go under **Other**. For a film read as a series, use **Search as: Movie**, or Move to category →
Movies. Its files stay movies on rescans.

**Downloaded data.** Details live in the library database, artwork in the app's cache. While idle and online, a few
titles at a time are checked against TMDB again: every 30 days, or every 7 for a show still airing. A new image is
downloaded only when TMDB changed it. Anything you chose (identification, artwork, a typed name) or an `.nfo`
provides stays. Missing artwork is fetched again. Files no title uses are removed after a scan. Settings →
Metadata → **Storage** shows the cache size and **Clear cache**.

**Episode pictures.** Episodes without a TMDB still or local thumb get a frame from the video. Three frames between
20% and 60% of the episode (past intros, before credits) are compared, and the clearest wins. This runs in the
background, one file at a time, and pauses during playback. On a show's page the backdrop changes to the focused
episode's picture.

**Title menu.** Hold A on a poster, press ☰, or long-press with the mouse or touch. Items: Play/Resume, Start over,
Open title page, Mark watched, Add to favorites, **Move to category** (Automatic, Movies, Series, Other), **Hide**,
**Change poster or backdrop**, Identify, and **File info** (size, container, video, audio and subtitle tracks; for a
show, the episode Play would start). A title page's ⋯ button lists what the page has no button for.

The artwork page lists every poster and backdrop TMDB has for the title (textless, your metadata language and
English). The one in use is marked. A uses one, *None* removes it (the title card or aurora shows instead), X
returns to the default. Chosen artwork survives *Re-identify*.

Hidden titles leave home, the categories and search. **Settings → Hidden titles** lists and unhides them.
**Remove from library…** takes a title out for good. Future scans skip its file or folder, and **Settings →
Removed titles** restores it. *Delete files from disk…* removes the video, its subtitles and artwork (or the whole
show folder, or a movie's own folder), after a second confirmation.

**Typing.** The on-screen keyboard runs A to Z in order, with ◀ ▶ keys for the cursor, a **Paste** key (Ctrl+V /
Shift+Insert; it shows while the clipboard has text), and LB (or Ctrl+Backspace) deletes a word. In the field, ⌨ on the
left turns the keyboard on or off, and ✕ clears the text. On the Identify page, the **Search** button under the field, or ☰, searches. On a physical keyboard, the arrow keys, Home, End and Delete work while you type.
For **Steam's keyboard**, press ⌨ or STEAM + X. Settings → **Text input → Steam keyboard** opens it automatically
when a text field is focused. With the search field empty, **Recent** lists the last searches that led to a title
(up to six). One press searches again.

**Identify.** The page lists the title's original file and folder names under *Original name*. Pick one to search
with it, then trim it with LB (delete word) if needed.

**Player controls.** The overlay rows, moved between with ▲▼: Back and the title at the top, the current and
remaining time, the seek bar (◀▶ seeks, A pauses), then the buttons. The playback buttons sit around Play. Small
steps are inside (back and forward 30 s, tap to jump, hold A to scrub), big ones outside (previous and next chapter,
previous and next episode). A button that doesn't apply leaves its place empty, so Play stays in the middle. At the
left edge is *after this episode* (play the next one or stop; episodes only). On the right are Volume, Subtitles and
Audio. For files with chapters, ▼ from the buttons (or the wheel) slides up a row of chapter tiles, each with a frame.
A jumps there, ▲ goes back.

**Episodes.** On a show's page, hold A (or press ☰, or long-press) for Play/Resume, Mark watched/unwatched and Add to
favorites. X still toggles watched. Favorite episodes get a **Favorites** tab before the seasons.

**Up next.** When credits start (a chapter called Credits or Ending, otherwise the last few percent), a card offers
the next episode. A plays it now and the current one counts as watched. B keeps watching the credits. With *after
this episode: play the next* on, it starts by itself after 15 s. On the volume button, ▲▼ change the volume and A
mutes. The mouse wheel changes it too.

**Subtitle and audio panels.** Moving through the list only highlights a track. A or a click switches to it, and the
panel stays open. B closes it. In the subtitle panel, LB/RB (or ▲ to the tab row, then ◀▶) switch between Tracks,
Style and Online.

**Look.** Settings → Appearance: **Text size** (Default, Large, Larger; Auto is Large on a TV), **Interface sounds** (soft sounds for moving,
choosing and notices; in the player only while paused; UI SFX "zen", CC0), **TV safe area** (Auto keeps text and
buttons clear of edges a TV may crop) and **Accent color** (Amber, Coral, Rose, Violet, Sky, Mint). Playback has
**Subtitle font** (DejaVu Sans, Sans-serif, Inter, Serif or Monospace), **size**, **line height** and **position**
(also in the player's Subtitles panel), and **Volume button** (Auto hides it on a TV, whose remote sets the volume). Watched titles and
episodes are dimmed everywhere until focused.

**Mouse and keyboard** work everywhere:

- Click a poster, button, row or an on-screen hint. Right-click or the mouse's Back button goes back.
- Adjustable rows show clickable ◀ ▶ arrows. In the player, move the mouse to show the controls, click the video to
  pause, double-click for fullscreen, click or drag the seek bar, and use the wheel for volume.
- Start typing on the home screen to search. F11 toggles fullscreen (also Settings → Appearance → Fullscreen in Desktop Mode), F10 opens Settings or the player controls,
  Backspace goes back.
- Buttons can show the control that presses them: Y on Search and Sort, View on Settings, L1/R1 at the ends of tab
  bars, A/B in dialogs. The glyphs follow the input you used last (Steam Deck, Xbox, PlayStation, Nintendo, keyboard
  or TV remote). They appear with the hint bar after two presses in a row do nothing, and hide while the mouse or
  touch is in use.

If one press acts twice (a menu opens and closes again), Steam sends keyboard keys alongside the gamepad. Kinazala
filters these duplicates. Setting the Steam Input layout to plain *Gamepad* avoids them.

Kinazala reads controllers only through the kernel's standard input devices. SDL's raw-HID drivers are off, so the
Deck's built-in controller is never reconfigured, and Desktop Mode's trackpad keeps working after it exits.

## Settings

Start/☰ on the home screen opens Settings.

- **Library folders:** add with the D-pad folder picker. SD cards, USB drives (`/run/media`) and mounted network shares (see *Network shares*) are listed. Each
  folder is *Auto* (default), *Movies*, *TV shows* or *Other*.
- **TMDB API key:** free from themoviedb.org → Settings → API. Or set `KINAZALA_TMDB_KEY`. Keys are checked when
  entered: a green ✓ means accepted, a red ✕ says why not. The OpenSubtitles key and login are checked the same way.
- **Matching** cleans release names first (BDRip, WEB-DLRip, x264, language and voice-over tags, file sizes, group
  credits, stray years). When TMDB finds nothing, it tries in turn: the title without the year, bracketed alternate
  titles (`Noroi [Проклятие]`), the folder name, and transliterated Russian or Ukrainian titles converted back to
  Cyrillic (`Na pososhok` → `На посошок`). Among results it prefers the one whose year matches.
- **Identify unmatched titles** retries titles that found no match. This also runs by itself when you add a working
  TMDB key. **Re-identify all titles** refetches the whole library (hand-identified titles keep their match). For one
  title, use *Identify…* in its title menu.
- **OpenSubtitles:** API key from opensubtitles.com/consumers. Username and password are optional and raise the
  download limit.
- Preferred subtitle and audio languages (English by default), autoplay, skip intros, night mode, home sorting, HDMI-CEC.
- **Sort & filter** per category: sort, genre, decade, hide watched, or fade watched titles instead.

## Network shares (SMB)

Kinazala reads local folders only, so a share on a NAS or another PC has to be mounted by the system first. Mount it
under `/mnt` (or `/media`, `/run/media`), which the app can see, and add the folder like any other. Mounted shares are
listed in the folder picker with a server icon. A scan, the poster grid and playback then work as with a local disk;
the first scan of a big share over Wi-Fi is slow, later ones only read what changed.

One way on Linux and SteamOS (needs `cifs-utils`, which provides `mount.cifs`):

1. Make the mount folder: `sudo mkdir -p /mnt/nas`.
2. Put the login in a file only you can read, `~/.smbcredentials`, then `chmod 600 ~/.smbcredentials`:
   ```
   username=me
   password=secret
   ```
3. Add one line to `/etc/fstab` (the first part is the server and share):
   ```
   //192.168.1.10/media  /mnt/nas  cifs  credentials=/home/deck/.smbcredentials,uid=1000,gid=1000,ro,vers=3.0,_netdev,nofail,noauto,x-systemd.automount,x-systemd.idle-timeout=60,x-systemd.mount-timeout=10  0  0
   ```
   `ro` keeps the library read-only. `x-systemd.automount` mounts it on first use and `nofail` keeps boot working when the
   server is off. After a SteamOS update, check that the line is still there.
4. `sudo systemctl daemon-reload`, then add `/mnt/nas` in Settings → Library folders.

When the share is not mounted (server off, no network), its titles are hidden and the home screen says the share isn't
connected, the same as an unplugged drive. They return with their watch state once it is back.

## HDMI-CEC

Kinazala talks to `/dev/cec*` through the Linux CEC framework. It works with USB adapters such as Pulse-Eight, and
with docks or monitors that expose CEC. It registers as a playback device, makes itself the active source, and maps
remote buttons to the controls above. Settings → *HDMI-CEC TV remote* shows whether an adapter was found.

## Development

```sh
# Build dependencies once (stops before the app module)
flatpak run org.flatpak.Builder --user --stop-at=kinazala --state-dir=$HOME/.cache/kinazala-fb build-dir org.kinazala.Kinazala.yml
# Build and test inside the SDK sandbox
flatpak build --filesystem=$PWD build-dir sh -c "cd $PWD && PKG_CONFIG_PATH=/app/lib/pkgconfig cmake --preset dev && cmake --build --preset dev && ctest --preset dev"
flatpak build --filesystem=$PWD --filesystem=home --socket=x11 --share=ipc --device=dri --socket=pulseaudio --share=network build-dir build/dev/kinazala --windowed
```

Git hooks: `pip install --user -r requirements-dev.txt && lefthook install`, once per clone. Commits then format C++,
and unformatted code can't be pushed.

Presets are in `CMakePresets.json` (CMake 3.25+). Build with `cmake --preset <name> && cmake --build --preset <name>`,
output in `build/<name>/`.

- `dev`: Debug, everyday builds. `ci`: the same with warnings as errors, the sanitizers, coverage and no QML-to-C++ compile (`KINAZALA_QML_CACHEGEN=OFF`, half the build time; the shipped app keeps it), as in CI (one build for the checks and the tests; `scripts/check.sh report` prints the coverage).
- `asan`: AddressSanitizer and UBSan alone (what `ci` adds to its warnings).
- `tsan`: ThreadSanitizer, local only. Qt isn't built with it, so it reports false alarms inside Qt. Known ones are
  in `tests/sanitizers/tsan.supp`.
- `coverage`: then `scripts/check.sh coverage` writes `build/coverage/coverage.html`.
- `profile`: optimized with frame pointers, for `perf record -g` with hotspot, or heaptrack.
- `release`: optimized.

ccache and mold are used when installed (`-DKINAZALA_FAST_TOOLS=OFF` turns that off).

Checks, the same ones CI runs: `scripts/check.sh` for everything, or `deps`, `format`, `fix`, `tidy`, `clazy`, `qml`,
`test`, `coverage`. Style: `.clang-format`, `.clang-tidy`, `.qmllint.ini`. `clazy` must be installed. `tidy`, `clazy`,
`qml` and `test` use `build/dev`, or `BUILD=`. Editors: clangd reads `.clangd`.

Developer flags: `--windowed`, `--add-folder <path>`, `--script "wait 2000; key Down; key Return; shot /tmp/a.png; quit"`.
`KINAZALA_MPV_DEBUG=1` gives verbose mpv logs.

Layout: `src/core` (scanner, filename parser, NFO, TMDB, SQLite library), `src/player` (libmpv Qt Quick item),
`src/input` (SDL3 gamepad, HDMI-CEC, key injection), `src/subs` (OpenSubtitles), `qml/` (UI).

## Caveats

- A `.flatpak` bundle runs only on the CPU architecture it was built on (x86_64 for the Deck).
- Matching, posters and summaries come from TMDB and need your own free API key (see Settings).
- Library folders must exist on the device. Titles on an unplugged drive are hidden, not deleted, and come back with
  the drive.
- Controller, HDMI-CEC and playback behavior is checked by hand on the Deck. The automated tests cover the core
  logic, the input mappings and the QML helpers.

## Contributing

Pull requests go against the `next` branch. See [CONTRIBUTING.md](CONTRIBUTING.md) for the steps and what CI
checks, and [CONVENTIONS.md](CONVENTIONS.md) for the house rules.

## License

GPL-3.0-or-later © figachit. See [LICENSE](LICENSE). Third-party licenses (icons, sound effects) are in `licenses/`.
