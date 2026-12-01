# Picture Framing (Fit and Fill) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or
> superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A button in the player switches between Fit and Fill, remembered per movie or series, and Fill also ignores
black borders that are part of the video.

**Architecture:** Fill is mpv's `panscan`. The choice is a column on `items` and `shows`, read through
`Library::playInfo`. Borders are measured by FFmpeg on a worker thread from frames sampled across the file, and applied
with mpv's `video-crop`.

**Tech Stack:** C++20, Qt 6 Quick and Qt Test, libmpv, FFmpeg, SQLite, Python (test clips).

**Spec:** `docs/superpowers/specs/2026-12-01-picture-framing-design.md`

## Global Constraints

- Two modes only, `Fit` (default) and `Fill`. Nothing that distorts the picture; no panel, settings entry or zoom steps.
- No framing control for trailers.
- Movies remember per video (all parts of a split movie together), series per show.
- Detection failure shows no error: Fill then works without a crop.
- User text through `qsTr()`; toasts read exactly `Picture: Fill` and `Picture: Fit`.
- New schema only as a new `step(11, ...)`; old steps unchanged.
- Docs and comments use no em dash and no marketing words (the docs lint scans every file).
- Before pushing: `ci` preset and `BUILD=build/ci scripts/check.sh` (see `CONTRIBUTING.md` on newer local tools).
- Work on branch `dev/improvements`. Never commit `.claude/settings.json`. Do not push without being asked.
- This clone has no Git identity: commit with `git -c user.name=... -c user.email=...`, using the values of the
  maintainer's earlier commits (`git log --no-merges`).

## Review Focus

1. Fit pressed, or another file loaded, while detection runs: the late crop must not apply (Task 5, step 4).
2. The next episode starts after a cropped one: no old crop on screen (Task 5, step 4).
3. A black or one-frame video: no crop, no crash (Task 4, `noUsableFrameGivesNoCrop`).
4. Video with non-square pixels: the crop is in stored pixels and the shape stays right (Task 4,
   `detectUsesStoredPixels`; Task 5, step 4).
5. Unplugged file, disc folder or unreadable file: no crop, no crash (Task 4, `unreadableGivesNoCrop`).

---

### Task 1: Test clips, and prove mpv can crop here

**Files:**
- Modify: `scripts/make-test-library.py` (the `libx264` arguments in `video()`)
- Commit as well: `.gitignore`, `README.md`, `org.kinazala.Kinazala.yml`, the spec and this plan

**Interfaces:**
- Produces: `testdata/library/Framing/` with a keyframe every second.

- [ ] **Step 1: Add `"-g", "24"` to the `libx264` arguments.** Without it a 5 s clip has one keyframe and every
  sampled position decodes frame 0.
- [ ] **Step 2: Regenerate and verify**

Run: `scripts/make-test-library.py && ffprobe -v error -skip_frame nokey -select_streams v -show_entries frame=pts_time -of csv=p=0 "testdata/library/Framing/Dunkirk (2017).mkv"`
Expected: five times, about 0, 1, 2, 3 and 4.

- [ ] **Step 3: Commit** the generator work and the documents as two commits:
  `feat(dev): add a dummy library generator for manual testing`, then `docs: design and plan for picture framing`.
- [ ] **Step 4: Throwaway check, not committed.** In `qml/Player.qml`, at the end of `load()`, set
  `panscan` to `1` and `video-crop` to `480x270+80+45`. Build, then run with temporary `XDG_*_HOME` folders:
  `./build/dev/kinazala --windowed --add-folder testdata/library/Framing`, play `Roman Holiday` and
  `Casablanca`, and take screenshots (the `shot` step of `--script`, or by hand).

Expected: Roman Holiday shows only the picture inside the yellow line, filling the window, square still square;
hardware decoding still active. Casablanca fills the window.
If `video-crop` or `panscan` has no effect, **stop and report**: the spec says step 2 is then revisited.

- [ ] **Step 5: Revert** with `git checkout qml/Player.qml`.

---

### Task 2: Remember the choice

**Files:**
- Modify: `src/core/Database.cpp` (`migrate()`), `src/core/Library.h` (Playback section),
  `src/core/LibraryPlayback.cpp`
- Test: `tests/tst_database.cpp`, `tests/tst_library.cpp`

**Interfaces:**
- Produces: `Library::playInfo(int)` has `"fill"` (bool); `Q_INVOKABLE void Library::setFill(int itemId, bool fill)`.

- [ ] **Step 1: Write the failing tests.** In `tst_database.cpp` set `kLatest = 11`. In `tst_library.cpp`:

```cpp
// Fit or Fill: a movie keeps its own (all parts together), episodes share their show's.
void fillFollowsMovieAndShow()
{
    QTemporaryDir data, media;
    const QString r = media.path();
    AppSettings settings;
    settings.setRoots({});
    settings.setExcludedPaths({});
    write(r, "Heat.1995.mkv", 'a');
    write(r, "Alien.1979.mkv", 'b');
    write(r, "Das.Boot.1981.CD1.avi", 'c');
    write(r, "Das.Boot.1981.CD2.avi", 'd');
    write(r, "Lost/Season 1/Lost.S01E01.mkv", 'e');
    write(r, "Lost/Season 2/Lost.S02E01.mkv", 'f');
    settings.addRoot(r, "auto");
    Library lib(&settings, data.path() + "/data", data.path() + "/cache");
    scan(lib);
    // assertions below
}
```

Ids come from `card(lib, title).value("id")`; episode ids from `lib.details("show", id)` as in `movedFilesKeepState`;
the second part of Das Boot from `playInfo(firstPart).value("nextId")`. Assert, in order: every item starts with
`fill == false`; `setFill(heat, true)` leaves Alien false; `setFill(part1, true)` makes part 2 true;
`setFill(s01e01, true)` makes s02e01 true and leaves Alien false; `setFill(s02e01, false)` makes s01e01 false; after
`scan(lib)` Heat is still true; `setFill(-1, true)` changes nothing.

- [ ] **Step 2: Run** `cmake --build --preset dev && ctest --preset dev -R "tst_database|tst_library"`.
  Expected: build error, `setFill` is not a member of `Library`.
- [ ] **Step 3: Implement.** `step(11, both("fill INT DEFAULT 0"))` with a comment line `// v11: Fit or Fill in the
  player.` `playInfo` reads the show's value for `kind == "episode"`, else the item's. `setFill` writes the show for
  an episode, else every id in `partList(itemId)`, with `m_db.writeQuiet`.
- [ ] **Step 4: Run** the same command. Expected: both pass.
- [ ] **Step 5: Commit** `feat(library): remember Fit or Fill per movie and series`.

---

### Task 3: The button

**Files:**
- Modify: `qml/Osd.qml`, `qml/Player.qml`, `CHANGELOG.md`, `DESIGN.md`

**Interfaces:**
- Consumes: `playInfo().fill`, `library.setFill(id, bool)`.
- Produces: `Osd.fill` (bool property), action key `"picture"`; in `Player.qml`, `property bool fill`,
  `function applyFraming()`, `function toggleFill()`.

- [ ] **Step 1: `Osd.qml`.** `pictureBtn` before `subsBtn`: `visible: osd.showTrackButtons`,
  `text: osd.fill ? qsTr("Fill") : qsTr("Fit")`, `onActivated: osd.action("picture")`. Add it to `buttons`
  before `subsBtn`, and as `picture` in `focusZone`'s `named`. `TrailerPlayer.qml` needs no change.
- [ ] **Step 2: `Player.qml`.** `load()` sets `fill = info.fill === true` and calls `applyFraming()`, which sets mpv
  `panscan` to 1 or 0. `toggleFill()` flips it, saves, applies, and toasts. Handle action `"picture"` and
  `Qt.Key_Z` in `keyActions` (ignored on auto-repeat by `oneShotKeys`: add `Qt.Key_Z` in `PlaybackOverlay.qml`).
- [ ] **Step 3: Docs.** `CHANGELOG.md`, `[Unreleased]`, Added: `- Player: a Fit / Fill button (key Z) enlarges the
  picture to cover the screen without distorting it, remembered per movie and series.` Under "Deliberate choices" in
  `DESIGN.md`, a `### Picture framing` entry: two modes only; a direct button, since two options did not justify a
  card; Fill also ignores black borders; remembered per movie and series.
- [ ] **Step 4: Check by hand** on the Framing clips. Expected: Casablanca, Sicario, Her and Searching show whole in
  Fit and cover the window in Fill with the square still square; ◀▶ reaches the button in order; the choice returns
  after leaving, carries from Twin Peaks E01 to E02, not to another movie; a trailer has no button.
  Then in Fill play `Amelie` (external SRT and ASS, from the Movies folder) and `The Matrix` (embedded): record
  whether subtitles stay fully on screen. If any is cut, report it before changing anything.
- [ ] **Step 5: Run** `scripts/check.sh qml && scripts/check.sh docs`. Expected: no new findings.
- [ ] **Step 6: Commit** `feat(ui): Fit and Fill button in the player`.

---

### Task 4: Measure black borders

**Files:**
- Create: `src/core/BlackBorders.h`, `src/core/BlackBorders.cpp`, `tests/tst_blackborders.cpp`
- Modify: `src/core/FrameGrabber.h`, `src/core/FrameGrabber.cpp`, `CMakeLists.txt` (source in `kinazala_core`, test
  in the first `foreach`)

**Interfaces:**
- Produces:

```cpp
namespace FrameGrabber {
// `count` frames from 10% to 90% of the running time, at stored size. Empty on failure or rotated video.
QList<QImage> samples(const QString &videoPath, int count);
}
namespace BlackBorders {
// The part of a frame that is not near black. Empty when it covers under a quarter of the frame.
QRect content(const QImage &frame);
// mpv's video-crop ("WxH+X+Y") for the union of what the frames showed; "" for no crop.
QString crop(const QList<QRect> &found, const QSize &frame);
// Blocking; call from a worker thread.
QString detect(const QString &videoPath);
}
```

- Rules: near black is luma 24 or less. A row or column counts as picture when more than 1% of its pixels are brighter.
  `detect` takes 8 samples. A dimension that loses under 1% keeps its full size. Sizes and offsets are rounded
  outward to even numbers, inside the frame. Rotated means a display matrix with a non-zero angle.

- [ ] **Step 1: Write the failing tests.** Frames are drawn with `QImage`; videos are Y4M files written by the test
  (`YUV4MPEG2 W64 H36 F10:1 Ip A1:1 C420jpeg\n`, then per frame `FRAME\n`, 64*36 luma bytes, 1152 bytes of 128;
  luma 16 is black, 235 is picture), so no sample media is needed.

| Test | Input | Expected |
| --- | --- | --- |
| `findsPictureInsideBorders` | 640x360 black, picture `QRect(80,45,480,270)` | `content` is that rect |
| `darkFrameIsIgnored` | black with a 40x40 white square | `content` is empty |
| `unionKeepsTheLargestPicture` | rects `(0,46,640,268)` and `(0,0,640,360)` | `crop` is `""` |
| `cropForSideBorders` | rect `(80,0,480,360)` in 640x360 | `"480x360+80+0"` |
| `thinBordersStay` | rect `(2,0,636,360)` | `""` |
| `noUsableFrameGivesNoCrop` | empty list; all-black Y4M; one-frame black Y4M | `""` |
| `detectReadsAVideo` | 50 frames, picture at rows 6 to 29 | `"64x24+0+6"` |
| `detectUsesStoredPixels` | same with `A64:45` | `"64x24+0+6"` |
| `unreadableGivesNoCrop` | missing path; a text file; a folder | `""` |

- [ ] **Step 2: Run** `cmake --preset dev && cmake --build --preset dev`. Expected: fails, `BlackBorders.h` missing.
- [ ] **Step 3: Implement.** `samples` reuses the file's `Decoder`, `open` and `frameAt(d, t, st->codecpar->width)`.
- [ ] **Step 4: Run** `ctest --preset dev -R tst_blackborders`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): detect black borders inside a video`.

---

### Task 5: Fill ignores borders

**Files:**
- Modify: `src/core/Library.h`, `src/core/LibraryPlayback.cpp`, `qml/Player.qml`, `CHANGELOG.md`
- Test: `tests/tst_library.cpp`

**Interfaces:**
- Consumes: `BlackBorders::detect`, `Player.qml`'s `fill` and `applyFraming()`.
- Produces: `Q_INVOKABLE void Library::requestCrop(int itemId)`; signal `void cropFound(int itemId, const QString &crop)`.

- [ ] **Step 1: Write the failing test** `cropIsAnsweredForEveryRequest`: with a scanned fake file (`write()`, not
  real video), `requestCrop(id)` emits `cropFound(id, "")` within 10 s (`QSignalSpy`); an unknown id emits nothing.
- [ ] **Step 2: Implement** like `requestFileInfo` (`QFutureWatcher` and `QtConcurrent::run`). Run
  `cmake --build --preset dev && ctest --preset dev -R tst_library`. Expected: PASS.
- [ ] **Step 3: `Player.qml`.** `applyFraming()` always clears `video-crop` (`""`) first, and in Fill calls
  `library.requestCrop(itemId)`. A `Connections` on `library` applies `crop` only when the id is the current
  `itemId`, `fill` is still true and `crop` is not empty.
- [ ] **Step 4: Check by hand.** Expected: The Godfather, The Lighthouse and Roman Holiday lose their borders in Fill
  and show them in Fit; Gravity and Dunkirk are never cut into the picture; pressing Fit at once after Fill leaves
  the whole frame; Twin Peaks E02 into E03 shows no old crop. Make one anamorphic clip in a temporary folder
  (`ffmpeg -i <Godfather clip> -vf setsar=64/45 ...`) and check the square keeps the same shape in Fit and Fill.
- [ ] **Step 5: Docs.** Extend the Task 3 CHANGELOG line with `Fill also leaves out black borders that are part of the
  video.` Set the spec's status to `built`.
- [ ] **Step 6: Run** `cmake --preset ci && cmake --build --preset ci && BUILD=build/ci scripts/check.sh`.
  Expected: tests pass; no findings in changed lines.
- [ ] **Step 7: Commit** `feat(ui): Fill leaves out black borders in the video`.
