# Kinazal

A minimal, controller-first movie and TV library for the Steam Deck's Gaming Mode.
Qt 6 / QML interface on top of **libmpv**, so every format mpv plays works,
with VAAPI hardware decoding on the Deck's GPU.

- Netflix-style home: Continue Watching, Next Up, Favorites, Recently Added, Movies, TV Shows
- Scans your folders. TV episodes are grouped into **Show → Season → Episode**
  (`S01E02`, `1x02`, `Season 1/03.mkv`, anime `- 03` and season-pack folders).
- Metadata from local Kodi `.nfo` / `poster.jpg` files first, then TMDB (optional free API key).
  **Identify…** fixes wrong matches or sets a title by hand.
- Resume position, watched state (automatic at 90%), favorites, next-episode autoplay, skip intro.
- Subtitles: embedded tracks and files next to the video are found automatically.
  The side panel switches tracks **live while the video keeps playing**. It also adjusts delay,
  size, position, colour and background, and searches OpenSubtitles.com (optional API key).
- Audio panel: track choice, night mode (dynamic range compression), speed, audio delay.
- Input: Deck controls / any gamepad (SDL3), keyboard, and TV remotes over **HDMI-CEC**.

## Install

```sh
./build.sh
```

The first build takes a while because it builds mpv. The app is installed as a per-user Flatpak (`org.kinazal.Kinazal`),
so the read-only SteamOS system is not touched.

### Add to Steam / Gaming Mode

1. In Desktop Mode open Steam → **Games → Add a Non-Steam Game to My Library…**, tick **Kinazal**, add it.
2. Optional: set the artwork from `steam/` (right-click the game → Properties / Manage → Set custom artwork):
   `grid-portrait.png` (capsule), `header.png` (wide capsule), `hero.png`, `logo.png`, `icon.png`.
3. Switch to Gaming Mode and launch it. The default **Gamepad** controller layout works as is.

## Controls

| Gamepad | Remote (CEC) | Keyboard | Browsing | Playing |
|---|---|---|---|---|
| A | OK | Enter | Open / select | Play / pause |
| B | Back / Exit | Esc | Back | Stop and go back (position is saved) |
| D-pad / left stick | Arrows | Arrows | Move | ◀▶ seek 10 s (hold to speed up), ▲▼ quick menu |
| Y | Red / Subtitle | F1, S | Search | Subtitle panel |
| X | Green | F2, A | Favorite / toggle watched | Audio panel |
| LB / RB | Channel − / + | PgUp / PgDn | Page / season | Previous / next chapter (or ±60 s) |
| LT / RT | Rewind / FF | — | — | Seek ±30 s |
| Start ☰ | Blue / Menu | Menu, F10 | Settings | Quick menu |

**Mouse and keyboard** work everywhere too:
- Click a poster, button or row to choose it. Right-click (or the mouse's Back button) goes back.
- Adjustable rows show clickable ◀ ▶ arrows. In the player, move the mouse to show the controls,
  click to pause, double-click for fullscreen and use the wheel to seek.
- Start typing on the home screen to search. F11 toggles fullscreen, F10 opens Settings or the quick menu,
  and Backspace goes back.
- On-screen hints switch between controller buttons and key names, depending on what you used last.

If one button press acts twice (a menu opens and closes again), Steam is sending keyboard keys
alongside the gamepad. Kinazal filters these duplicates, and switching the Steam Input layout to plain
*Gamepad* avoids them entirely.

The quick menu (▲/▼ while playing) contains Pause, Subtitles, Audio, Next chapter, Next episode and Exit,
so a remote with only arrows, OK and Back can reach everything.

## Settings

Everything is set inside the app (Start/☰ on the home screen). The settings are:

- **Library folders**: add with the D-pad folder picker. SD cards and USB drives under `/run/media` are listed.
  Each folder is *Auto* (default), *Movies* or *TV shows*.
- **TMDB API key**: free from themoviedb.org → Settings → API. You can also set the `KINAZAL_TMDB_KEY` environment variable.
- **OpenSubtitles**: API key from opensubtitles.com/consumers; username/password are optional and raise the download limit.
- Preferred subtitle/audio languages, autoplay, skip intros, night mode, home sorting, HDMI-CEC.

## HDMI-CEC

Kinazal talks to `/dev/cec*` through the Linux kernel CEC framework. It works with USB adapters such as Pulse-Eight,
and with docks or monitors that expose CEC. It registers as a playback device, makes itself the active source,
and maps remote buttons to the controls above. Settings → *HDMI-CEC TV remote* shows whether an adapter was found.

## Development

```sh
# Build dependencies once (stops before the app module)
flatpak run org.flatpak.Builder --user --stop-at=kinazal --state-dir=$HOME/.cache/kinazal-fb build-dir org.kinazal.Kinazal.yml
# Iterate inside the SDK sandbox
flatpak build --filesystem=$PWD build-dir sh -c "cd $PWD && PKG_CONFIG_PATH=/app/lib/pkgconfig cmake -S . -B build -G Ninja && ninja -C build && (cd build && ctest)"
flatpak build --filesystem=$PWD --filesystem=home --socket=x11 --share=ipc --device=dri --socket=pulseaudio --share=network build-dir build/kinazal --windowed
```

Developer flags: `--windowed`, `--add-folder <path>`, `--script "wait 2000; key Down; key Return; shot /tmp/a.png; quit"`.
Set `KINAZAL_MPV_DEBUG=1` for verbose mpv logs.

Layout: `src/core` (scanner, filename parser, NFO, TMDB, SQLite library), `src/player` (libmpv Qt Quick item),
`src/input` (SDL3 gamepad, HDMI-CEC, key injection), `src/subs` (OpenSubtitles), `qml/` (UI).
