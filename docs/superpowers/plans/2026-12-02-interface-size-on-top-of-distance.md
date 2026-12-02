# Interface Size on Top of Distance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Interface size is Smaller, Default, Larger or Largest, added to a base size that Viewing distance gives.

**Architecture:** A pure `DisplayInfo::textScaleFor()` holds the rule; `AppSettings` migrates the saved value; `Main.qml`, `main.cpp` and the Settings row use them.

**Tech Stack:** C++20 / Qt 6, Qt Test.

**Spec:** `docs/superpowers/specs/2026-12-02-interface-size-on-top-of-distance-design.md`

## Global Constraints

- No new dependency; `qsTr()`; compact QML; `DESIGN.md` and `CHANGELOG.md` in the same commit.
- Commits: `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com` with the session attribution; never commit `.claude/settings.json`; no push.
- Tests: `cmake --build --preset dev && ctest --preset dev`; QML suite `QT_QPA_PLATFORM=offscreen build/dev/tst_qml` (read `^FAIL` and `Totals`).
- Never run an isolated `dbus-run-session`/`kwin_wayland` session (it breaks Flatpak's document portal).
- After the last task, `./build.sh install` and confirm `Installed.`

## Review Focus

- A saved `large` or `larger` before this version: migrated once, idempotent, and an unknown string acts as Default.
- Every distance crossed with every size stays between 0.8 and 1.4, and Default at Couch equals the old Auto at Couch (1.1).
- The app font weight follows the scale at start and when the setting or the distance changes.

---

### Task 1: The rule, the migration and the setting

**Files:** Modify `src/core/DisplayInfo.h`, `src/core/DisplayInfo.cpp`, `src/core/AppSettings.cpp`, `src/core/AppSettings.h`, `src/main.cpp`, `qml/Main.qml`, `qml/Settings.qml`, `tests/tst_displayinfo.cpp`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:** `Q_INVOKABLE static double DisplayInfo::textScaleFor(const QString &distance, const QString &size)`: base 1.1 for `couch`, else 1.0; offset `smaller` -0.1, `larger` +0.1, `largest` +0.2, anything else 0; clamped to [0.8, 1.4]. `AppSettings` migrates `ui/textSize` (`auto`, `default` to `default`; `large` to `larger`; `larger` to `largest`). Default value `"default"`.

- [ ] **Step 1: Failing tests** in `tst_displayinfo.cpp`: `textScaleByDistanceAndSize` (close/desk default 1.0, couch default 1.1; couch + largest 1.3; close + smaller 0.9; an unknown size is default; every distance by size in [0.8, 1.4]); `oldTextSizesMigrate` (`auto`, `default`, `large`, `larger` become `default`, `default`, `larger`, `largest`; applied twice leaves `larger` as `larger`... because `larger` is also an old value, migrate once only: mark `ui/textSizeMigrated` true and skip afterwards). Run → FAIL.
- [ ] **Step 2: Implement** `textScaleFor`, the migration with its marker, the new default. `main.cpp`: the font is Medium when `DisplayInfo::textScaleFor(displayInfo.distance(), settings.textSize()) >= 1.1`; reconnect on `textSizeChanged` and `DisplayInfo::changed` as before. `Main.qml`: remove the `textSize` property; `Binding { target: Theme; property: "textScale"; value: displayInfo.textScaleFor(app.distance, settings.textSize) }`. Fix the About "Screen" row text (it printed `app.textSize`).
- [ ] **Step 3: Settings row.** `Interface size`: `defaultText: qsTr("Default")`, `changed: settings.textSize !== "default"`, `reset` to `"default"`, options Smaller, Default, Larger, Largest (keys `smaller`, `default`, `larger`, `largest`), detail `qsTr("A step smaller or larger than your viewing distance suggests.")`; update the Viewing distance detail to drop "interface size" Auto wording.
- [ ] **Step 4: Docs.** `DESIGN.md`: the Viewing distance line (Interface size is relative; base by distance) and the Text size section; `CHANGELOG.md`.
- [ ] **Step 5: Verify.** All tests, `all_qmllint` (only the 10 known), format, docs. Offscreen app run with a seeded `ui/textSize=large` config: the file reads `larger` after start and About's Screen row shows the scale.
- [ ] **Step 6:** Commit `feat(ui): Interface size is relative to Viewing distance`; `./build.sh install`; confirm `Installed.`
