# Interface sounds

Every interaction that plays a sound, grouped into the cues the app knows. Each cue is one WAV file in
`sounds/<cue>.wav` (installed to `share/kinazala/sounds`), so trying another sound set means replacing files.
Code: `src/UiSounds.cpp` (playing, ranking, gating), hooks in `qml/Main.qml`, `Button.qml`, `SettingRow.qml`,
`Settings.qml`, `SidePanel.qml`, `ConfirmDialog.qml`, `Toast.qml`, `HoldAction.qml`, `OnScreenKeyboard.qml`,
`Identify.qml`. Setting: Settings → Appearance → **Interface sounds** (on by default).

## Rules

- **In the player only while paused.** While a film plays nothing sounds, not even its menus; paused, the
  controls, Subtitles, Audio and Go to time sound as anywhere else, at the same level. Trailers are silent.
- **One sound per press.** Opening or closing a page or menu outranks the press or B that did it. A press can raise several cues (A on Favorite: activate, toggle-on, a toast). They're
  gathered for 40 ms and only the highest-ranked plays (rank order below, low to high).
- **Settings rows** sound only when the row under focus changes (a refresh or moving past rows stays quiet).
- **Only in answer to the user.** Cues for user actions play only within 400 ms of a key, button, click or touch,
  so a page loading or refreshing stays quiet. Notices (drive gone/back, toasts) play by themselves.
- **Held d-pad:** one tick for the first step, not every repeat (calm when scrolling a long grid).
- **Volume** 45%, below the film's level.

## Cues (low to high rank)

| Cue | Interactions | zen (now) | snd-lib |
|---|---|---|---|
| `edge` | A press that goes nowhere: d-pad at the end of a row/grid/list, A or L1/R1 with nothing to do | blocked | disabled |
| `move` | D-pad moves focus: tiles in the row and grid, buttons, menu rows, settings rows, season tabs, episodes | release (hover's brush noise sounded different every time) | tap (tap_01–05, rotated) |
| `activate` | A on a tile or button, X / Y / ☰ / View actions, a click | press | button |
| `type` | On-screen keyboard keys, typing in a field (search, Identify, API keys) | typing | type (type_01–05) |
| `adjust` | ◀▶ on a value: Settings choices, subtitle size, line height, delay, position, colour; audio delay, speed | progress-step | tap |
| `hold` | Holding A until the title menu or Sort & filter opens | long-press | button |
| `choose` | Picking one of a set: a subtitle or audio track, a radio-style option | select | select |
| `switch` | L1/R1: categories on Home, tabs in panels | swipe | swipe |
| `page-close` | A page closes (B, or leaving after an action); replaces B's own silence | back | transition_down |
| `menu-close` | A dialog, menu, side panel, Sort & filter, Go to time or file info closes | close | transition_down |
| `page-open` | A page opens (title page, Settings, Search, Identify); replaces the press's click | forward | transition_up |
| `menu-open` | A dialog, menu (title menu, Move to…), side panel (Subtitles, Audio), Sort & filter, Go to time, file info opens; replaces the click | open | transition_up |
| `info` | A toast that comes by itself; one confirming a press (added to favourites) stays quiet, the press already spoke | notification | notification |
| `connect` | A drive is back, its titles return | connect | notification |
| `toggle-off` | Switch or toggle turned off: Settings switches, Watched, Favorite, Search as | toggle-on, 4 semitones lower (zen's own toggle-off didn't sound related) | toggle_off |
| `toggle-on` | The same, turned on | toggle-on | toggle_on |
| `remove` | A title removed from the library or deleted from disk | delete | caution |
| `disconnect` | A drive was removed, its titles hidden | disconnect | caution |
| `success` | Identify matched a title, a series/movie conversion done | success | celebration (1 s, long) or select |
| `warning` | (reserved) a consequential state needs review | warning | caution |
| `error` | An error dialog (couldn't save the library, …) | error | caution |

Not given a sound, on purpose: B itself (the page or menu it closes speaks for it), hover with the mouse (too frequent), scrolling, hints appearing, background work
(scanning, artwork), buffering, everything in the player (play, pause, seek, skip, volume, up next).

## The two libraries

- **UI SFX** (github.com/romainsimon/uisfx), **zen** pack: 78 cues, every one of ours has its own sound; short
  (0.1–0.6 s) and level-matched (−11 dB peaks). Audio is **CC0**, so it ships with the app
  (`licenses/uisfx-audio-CC0.txt`). In use now.
- **snd-lib** (github.com/snd-lib/snd-lib): 3 kits (01 sine, 02 piano, 03 industrial), each with 18 sounds:
  button, caution, celebration, disabled, notification, progress_loop, ringtone_loop, select, swipe (×5),
  tap (×5), toggle_on, toggle_off, transition_up, transition_down, type (×5). **Enough** for the cues above with
  some sharing (column above): 13 distinct sounds for 19 cues. Gaps: no own sound for success (celebration is a
  1 s fanfare), delete, drive connect/disconnect, long press; warning and error share caution. The tap, swipe and
  type variants are a plus (no machine-gun repetition). **Licence:** code MIT, but the audio's copyright stays
  with the sound designers, "may be used free of charge" per snd.dev; check snd.dev's terms allow redistributing
  the files inside an open-source Flatpak before shipping them. Files come as one sprite per kit
  (`assets/sounds/sprite/0N/audioSprite.ogg` + `audioSprite.json` with start/end times), so they'd be cut into
  per-cue WAVs with ffmpeg (`-ss start -to end`).
