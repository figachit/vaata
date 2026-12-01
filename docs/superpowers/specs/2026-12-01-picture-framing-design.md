# Picture framing: Fit and Fill

Date: 2026-12-01. Status: built.

## Intent

Videos whose shape does not match the screen show black bars. The viewer wants to get rid of them during playback
without distorting the picture. Mismatched shapes are the main case. Black borders that are part of the video are an
edge case, handled second.

## Goals

- One button in the player controls switches between **Fit** (whole picture, the default) and **Fill** (picture
  enlarged until the screen is covered, the overflow cut off equally on both sides).
- Fill also ignores black borders inside the video (step 2).
- The choice is remembered per movie, and per series for episodes.

## Not goals

- No stretching or any other distortion.
- No in-between zoom levels, manual crop, settings page entry, panel or card.
- No framing control for trailers.

## Approaches considered (border detection)

| Approach | Trade-off | Result |
| --- | --- | --- |
| Sample frames from the file with FFmpeg in the background, then set mpv's crop | Sees many scenes and leaves playback decoding alone; short delay; no disc folders | **Picked** |
| Measure during playback with an FFmpeg filter inside mpv | Likely gives up zero-copy hardware decoding while it runs; dark openings mislead it | Dropped |
| Measure the frame on screen when Fill is chosen | Smallest, but one dark scene gives a wrong crop for a whole series | Dropped |

## Decided by the user

- Two modes only: Fit and Fill.
- A button that switches directly. A card was not justified for so few options.
- Fill handles baked-in borders automatically. There is no separate option.
- Movies remember per video, series per show.
- Detection samples the file (approach picked above).

## Design (builder's calls unless listed above)

### Step 1: Fit and Fill

- Button first at the left of the controls, then the next episode button and volume (moved there too, for balance). Its icon shows the
  current mode and its tip names it. (Changed after the first build, on the user's request.)
  A press switches the mode and shows a toast: "Picture: Fill" or "Picture: Fit". Not shown for trailers.
- Keyboard shortcut `Z`.
- Fill sets mpv `panscan` to 1, Fit sets it to 0. Every newly loaded file gets its own saved mode, so nothing
  carries over from the previous one.
- Storage: a new `Database::migrate()` step adds the mode to `items` and `shows`. Episodes read and write the show's
  value. Movies use the item's value; all parts of a split movie share one choice. No saved value means Fit.
- A show or movie that is identified again may lose the saved mode. That is acceptable.

### Step 2: borders inside the video

- Detection runs only in Fill, in a worker thread, next to `FrameGrabber`. Playback fills at once and the crop is
  applied when the result arrives. A result for a file that is no longer playing is thrown away.
- Sample about 8 frames between 10% and 90% of the running time. In each, find the rectangle that is not near black.
  Ignore frames that are almost entirely black. Use the union of the rectangles, so the crop errs toward keeping
  black rather than cutting picture, also in movies that change shape.
- No crop when no frame is usable, when the borders are under 1% of the width or height, when the video is stored
  rotated, for disc folders, or when decoding fails. Fill then behaves as in step 1. No error is shown.
- Apply with mpv `video-crop`, in source pixels. Clear it in Fit and on every new file.
- Results are measured again for each file and are not stored.

## To verify before building

- `video-crop` and `panscan` work with the libmpv render API this app draws through, with hardware decoding on.
  If `video-crop` does not, stop and revisit step 2.
- In Fill, text subtitles stay fully on screen. Styled and picture-based subtitles may be cut; record what happens
  and bring it back before changing anything.

Result: embedded and external text subtitles and a plain ASS file stay on screen. A picture (PGS) subtitle placed
in a cropped bottom border moves up into the picture in Fill and stays whole. ASS with fixed positions is untested.

## Done when

- A 4:3, a 16:9 and a 2.39:1 clip fill a 16:10 screen in Fill and show whole in Fit, with no distortion.
- A clip with a black frame around a small picture fills the screen in Fill and shows the frame in Fit.
- A mostly dark clip is not cropped into its picture.
- The choice returns after leaving and resuming, and carries to the next episode but not to another movie.
- `scripts/make-test-library.py` makes clips for these shapes and borders.
- Qt Tests cover detection and the remembered choice. `CHANGELOG.md` has an entry, and "Deliberate choices" in
  `DESIGN.md` records the decisions above.
