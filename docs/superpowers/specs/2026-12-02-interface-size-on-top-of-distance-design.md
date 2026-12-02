# Interface size as a step on top of Viewing distance: design

## Intent

Interface size had an Auto option that meant "whatever Viewing distance says", next to fixed sizes, so the two settings
looked redundant. The user asked how they work together. They are different: distance is the situation, size is the
user's preference. Size becomes relative to what the distance suggests, with no Auto.

## Goals, non-goals, anti-goals

- Goals: Viewing distance sets a base size; Interface size moves it up or down in steps. Existing choices carry over.
- Non-goals: TV safe area, the volume button and row spacing (they stay with Viewing distance); the window-size scaling
  (`Theme.scale`), which is separate.
- Anti-goal: a setting whose Default does something different on each distance without saying so.

## Design

- Base text scale by distance: Close 1.0, Desk 1.0, Couch 1.1.
- Interface size: Smaller (-0.1), Default (0), Larger (+0.1), Largest (+0.2), added to the base and kept between 0.8 and
  1.4. Default is the new default. The help line says it is relative to the viewing distance.
- `DisplayInfo::textScaleFor(distance, size)` (static, also callable from QML) is the one place that works it out;
  `Main.qml` binds `Theme.textScale` to it. The app font is Medium when the scale is 1.1 or more (was: Large or Larger,
  or Auto on a TV).
- Saved values carry over once: `auto` and `default` become `default`, `large` becomes `larger`, `larger` becomes
  `largest`. The setting key stays `ui/textSize`, with the values `smaller`, `default`, `larger`, `largest`.
- (call) The old absolute Large at the Couch (1.1) is now Default there; the old Default at the Couch (1.0) is Smaller.
- `DESIGN.md` (the Viewing distance line and Text size section) and `CHANGELOG.md` change with it.

## Done when

The Interface size row offers Smaller, Default, Larger, Largest; at Couch Default looks as Auto did; a saved Large becomes
Larger; the tests and checks pass; the app is reinstalled.
