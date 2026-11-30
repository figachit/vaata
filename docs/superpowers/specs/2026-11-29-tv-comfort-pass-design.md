# TV comfort pass: design

## Intent

Make the app calmer and easier to read from a couch: a quieter list focus, roomier Settings, clearer counts and
empty states, more covers per row, a blinking caret and an About section that says what the app is built from.

Not in scope: cover, button, pill and key focus; player panel row heights; any animation for hiding titles.

## Approaches

Compared on the choices page (https://claude.ai/artifact/X4wiGYUdomUEhM5DvRBjg7). The maintainer picked each
option below. Where a pick differs from the recommendation, it says so.

## Decided

1. **List focus: fill only** (recommended was a softer ring). Settings rows and categories, player panels, pickers
   and Identify lists: focused = white 14%, no ring. Help text still steps up one level. This mark is about 1.5:1
   on `bg`, under the 3:1 rule in `DESIGN.md`; that was shown and accepted. High contrast keeps today's 2 px ring
   (and gets the new fill).
2. **Settings rows: three heights by screen,** Settings only. Handheld: as before (52 and 58 px on the Deck). TV up
   to about 1080p (UI scale under 1.6): comfortable (60 and 68). Above: roomy (68 and 76). Values at Deck size;
   heights still come from `pad()` and the text. This replaced the first pick, roomy everywhere.
3. **Tab count badge: inverse in two steps.** Not selected: `textDim` chip, `bg` number. Selected: `text` chip,
   `bg` number. Focused: `bg` chip, `text` number. Applies to Home categories, seasons and search filters.
4. **Empty states.** "Nothing in Other yet", "No movies yet", "No series yet". Every two-sentence message puts one
   sentence per line (an explicit break inside the translated string): the Other category, Hidden titles, and the
   unplugged drive on playback failure. Movies and Series say "Add a folder with videos in Settings."
5. **Covers per row: up to 9.** Minimum cover width 112 to 110 px, so the Deck shows 9.
6. **No animation** for titles under covers.
7. **Caret blinks,** 500 ms on and 500 ms off, only while the field shows it. It restarts solid on every edit or
   cursor move. Reduce motion keeps it steady.
8. **About:** rows for the app, mpv, FFmpeg and Qt versions, read at run time, then "Licenses and credits ›". That
   page lists mpv, FFmpeg, Qt, SDL, libass, libplacebo, libdvdread, libdvdnav, libbluray, libudfread, uchardet,
   libXpresent, libdisplay-info, yt-dlp, SQLite, Inter, Tabler Icons and UI SFX, each with version (where it has
   one) and license, plus: "This product uses the TMDB API but is not endorsed or certified by TMDB." The screen
   details already in About stay.

Later change: "Licenses and credits" is a dialog with a compact, left-aligned list, not a page.

## Builder's calls (check these)

- A category selected while focus is in the rows drops from 16% to 8% white, or it would look more focused than the
  focused row. Row hover drops from 8% to 5%.
- Settings category rows grow with the same three sizes (46, 54, 60 px).
- The screen thresholds above.
- Library versions on the credits page are written in one list, with a test that fails when a tag in the Flatpak
  manifest differs. License names are checked against each project, not written from memory.
- The credits page shows license names, not full license texts, and the TMDB notice as text without their logo.

## Constraints and checks

Whole pixels at every screen and text size. Update `DESIGN.md` (focus, rows, badges, caret, plus Deliberate choices
for picks 1 to 8), `CHANGELOG.md` and the `coverColumns` comment. New user-facing text goes through `qsTr()`. Look at
every change fullscreen at 1280×800 and at 1080p with Large text. Pass `scripts/check.sh` on the `ci` build.
