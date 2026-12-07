# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow
[Semantic Versioning](https://semver.org/). The project is in alpha: the current version is `1.0.0-alpha.1`, a beta
(`1.0.0-beta.1`) comes next, and `1.0.0` is the first release.

Maintenance rule: every user-facing change lands an entry under `[Unreleased]` in the matching
category (**Added · Changed · Deprecated · Removed · Fixed · Security**), grouped one heading
per category. Cutting a release renames `[Unreleased]` to `[x.y.z] - YYYY-MM-DD`, bumps the
version manifest in the same commit, and opens a fresh `[Unreleased]`. A pulled release keeps
its section, tagged `[YANKED]` after the date. Pre-first-release there
are no dated version sections: per Keep a Changelog, version headings correspond to real tagged
releases, so unreleased work stays under `[Unreleased]` until the first tag is cut.

## [Unreleased]

### Added

- First-run setup: a wizard on a fresh install asks how you watch, where your films are, your TMDB key and, optionally, your OpenSubtitles key. The keys can be sent from your phone with a QR code, in setup and in the key dialogs in Settings. Settings, About, "Run setup again" opens it any time and removes nothing.
- Settings works with a mouse: a switch flips when you click it, values have ‹ › buttons, options can be clicked, and a library folder has a Remove button. Clicking a row only selects it.
- Season tabs show the number of episodes instead of watched of all, in the accent colour when some are new.
- Desktop: the round Search and Settings buttons show their label when the pointer is over them, as they do when focused.
- The hint bar shows hold actions: Hold A for the title menu, Sort and filter and season actions, on Home, a show's page and Search.
- Text fields (Search, Settings): click to place the caret, drag or double-click to select, Ctrl+A, Shift+arrows, Ctrl+C and Ctrl+X, and typing over a selection.
- Desktop: over a poster, category tab, season tab or episode the hint bar shows what a click and a hold do with the mouse.
- Search: the keyboard, field and filters sit on a frosted bar that the results scroll under, as on Home.
- A missing or rejected TMDB key shows a notice on Home that opens Settings on the key row, instead of a red dot on the Settings button.
- Settings: a Use defaults button at the top of a section that has changed settings puts them back, after asking.
- Settings: the folder Remove button is a red pill when you reach it with the keys, the sidebar is as wide as its longest name needs, and the OpenSubtitles note is gone.
- Settings, About: "Detected display" says Built-in screen or External screen, not Handheld or TV, since a laptop and a Steam Deck look the same to the check.
- Settings: Viewing distance (Auto, Close, Desk, Couch) replaces Display (Handheld or TV). Interface size (Smaller, Default, Larger, Largest) replaces Text size and is a step from the size the distance suggests. Auto still reads the screen; a saved Large or Larger carries over as Larger or Largest, which on a TV looks one step bigger than before.
- Settings: every choice among named options (text size, display, subtitle font, accent colour and more) is a pill that pops a list out; numbers keep their ‹ › arrows. A closed select is not changed with the arrows or D-pad: open it first.
- Settings, Experiments: a Favorites tab first on Home, shown while there are favorites. Its covers carry no heart.
- Desktop: touchpad scrolling now glides and slows to a stop.
- Artwork: the screen stops redrawing itself once its pictures have loaded.
- Artwork: clicking a picture no longer makes its row jump.
- Artwork: a Use default button appears once you have picked a cover or backdrop yourself.
- Series: hold a season tab (A, ☰ or a long press) to mark the whole season watched or unwatched.
- Settings: ◀ past a library folder's first type moves to its Remove button, so it can be removed with arrows or the D-pad.
- Button hints show only when you use a keyboard, controller or remote, never for the mouse.
- Space works like Enter on every screen, also when held. In the player Space does what Enter does on the focused control, and plays or pauses only on the seek bar or when the controls are hidden.
- Screen readers can name every button and Settings control and read its value.
- Player: a Fit / Fill button (key Z) enlarges the picture to cover the screen without distorting it, remembered per movie and series. Fill also leaves out black borders that are part of the video.
- Settings, Appearance, High contrast: brighter text and lines, a stronger focus ring and darker shading behind text on pictures.
- Settings, About: mpv, FFmpeg and Qt versions, and a Licenses and credits dialog with every library, font, icon and sound set and the TMDB notice.
- The text caret blinks (steady with Reduce motion).
- Settings, Remote and controller, Ask before quitting (on by default): off lets B on Home close the app at once.
- Settings: Covers per row (Auto, 5 to 9) in Appearance. Posters are fetched at a size that keeps the covers sharp for it and for the screen.
- Settings, Appearance, Display (Auto, Handheld, TV): Auto now reads the connected screens instead of testing for 1280×800, so a TV at that size or a handheld at 1080p gets the right text size, safe area and volume button. Settings, About lists what it read.
- Search: the recent searches end in a Clear entry, and sit right under the field, above the filters.
- Docs standard: LICENSE (GPL-3.0-or-later), CHANGELOG, CONVENTIONS, a docs lint in CI, a generated README banner with version, license and Qt pills, and the `next` branch workflow in CONTRIBUTING.md.

### Changed

- A focused list row (Settings, player panels, pickers, Identify) is marked by a fill without a ring; High contrast keeps the ring.
- Settings rows are roomier on a TV, and roomier again above 1080p. The Deck keeps its row height.
- Tab counts use inverse colors for contrast.
- Empty categories have a short title, and two-sentence messages put each sentence on its own line.
- After Android TV's design guidelines: action rows in Settings (Add folder…, Update library) are plain rows instead of a button inside a row, the TV safe area is 5% at the sides, and the Home and title page backdrops are cropped from the top right so the subject stays clear of the text.
- File info: the four figures wrap and are measured with a margin, so a long file type is no longer cut off. Identify results fade out at the edge where more rows are hidden, as the panels do.
- On/off options in the player panels (Night mode, Use my style) are switches like in Settings, and the focused row's ring is a softer grey instead of near white.
- The number on the focused category tab is darker so it reads clearly, and a filtered tab shows its "shown/total" count without the accent background.
- Interface wording: errors now say what happened and what to do instead of showing system or tool messages, developer words (scan, metadata, cache, "Watch state") are gone, and the same idea has one name everywhere (update your library, Series, drive, saved images, sign in). Error dialogs close with Close instead of OK or Back, and the favorite button reads Add to favorites or Remove from favorites.
- The focused row in Settings, the player panels, the folder picker and Identify is now a faint fill with a light ring, not a solid white bar.
- In Settings, ◀ ▶ step the value of the focused row, and ◀ on the first value (or on a row with no value, such as a switch) goes back to the categories, as B does. A flips a switch, runs a button or opens a page. Values no longer wrap around at the ends.
- README shortened to install, usage, caveats, contributing and license. The controls manual, settings, network share and HDMI-CEC how-tos and the development notes were removed (the development notes now live in `CLAUDE.md`).

### Fixed
- Desktop: the mouse's hint bar shows only after the pointer has rested on an item for 0.7 s, so it does not flash as the pointer crosses the screen.
- A mouse click no longer flashes the hold ring: it starts after 300 ms instead of 150 ms.
- Hovering across Home's row no longer makes the hint bar at the top blink between titles; it fades like the bottom one.
- Hover works on covers, category tabs, season tabs and episodes without clicking first: the item that hid the cursor sat over the whole window and took the hover from everything under it.
- The hint bar keeps its height when it shows or hides, so a page no longer jumps at the larger Interface sizes.
- Covers in the grid are sharp on scaled screens: they decode at the screen's real pixel width, not the logical one.
- `./build.sh` works from a clone on an NTFS, exFAT or FAT drive: it builds in the home folder.
