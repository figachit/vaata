# Experiments and Favorites Tab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An Experiments section in Settings with two switches (Favorites tab, Hide All tab) that change Home's tabs.

**Architecture:** `Library` learns a `favorites` collection key; `Theme.homeCategories()` builds the tab list from two new settings; Home and the Settings page follow them.

**Tech Stack:** C++20, Qt 6 Quick, Qt Test, Qt Quick Test.

**Spec:** `docs/superpowers/specs/2026-12-02-experiments-and-favorites-tab-design.md`

## Global Constraints

- Whole pixels, `qsTr()`, compact QML style, no new dependency.
- `DESIGN.md` (Deliberate choices) and `CHANGELOG.md` (`[Unreleased]`) in the same commit as the behaviour.
- Commits: `git -c user.name=deck -c user.email=9382811+figachit@users.noreply.github.com`, session attribution lines; never commit `.claude/settings.json`; no push.
- Test commands: `cmake --build --preset dev && ctest --preset dev`; one QML test: `QT_QPA_PLATFORM=offscreen build/dev/tst_qml <Case>::<test>`.
- App runs for checks are offscreen with `XDG_*` directories in a new scratchpad folder.
- After the last task, run `./build.sh install` in the background and say so.

## Review Focus

- Both switches on and off in every combination, including all of Favorites on and All hidden: the tab list is never empty and never repeats a key (Task 2).
- The saved category is a tab that is now hidden: Home opens on the first tab (Task 2).
- The switch changed in Settings while Home is underneath: the tabs and the grid follow when Home is shown, with no stale count (Task 2).
- A favorite title that is hidden or missing: not in the Favorites tab or its count (Task 1).

---

### Task 1: Favorites collection

**Files:** Modify `src/core/LibraryCards.cpp` (`collect`, `gridCounts`), `tests/tst_library.cpp`.

**Interfaces:** Produces `Library::browseGrid("favorites", opts)` and `gridCounts({{"favorites", opts}})` that count and list the visible cards whose `favorite` is true.

- [ ] **Step 1: Failing test** `favoritesAreACollection` in `tst_library.cpp`: scan two movies (`Heat.1995.mkv`, `Alien.1979.mkv`); `lib.toggleFavorite("movie", heatId)`; `QCOMPARE(lib.browseGrid("favorites", {}).size(), 1)` with title Heat; `gridCounts({{"favorites", {}}, {"all", {}}})` is `1` and `2`; toggling again gives `0`; hiding Heat (`lib.setHidden("movie", heatId, true)` after favoriting) gives `0`.
- [ ] **Step 2:** Run `build/dev/tst_library favoritesAreACollection` → FAIL (0 results).
- [ ] **Step 3: Implement.** In `collect()`: `what == "all" || (what == "favorites" ? v.toMap().value("favorite").toBool() : section == what)`. Same condition in `gridCounts()`.
- [ ] **Step 4:** Test passes; `ctest --preset dev` passes. Commit `feat(library): favorites as a collection`.

### Task 2: The switches, the tab list and Home

**Files:** Modify `src/core/AppSettings.h`, `qml/Theme.qml`, `qml/Home.qml`, `qml/LibraryGrid.qml`, `qml/Settings.qml`, `qml/IconData.qml`, `tests/qml/tst_theme.qml`, `DESIGN.md`, `CHANGELOG.md`.

**Interfaces:**
- `AppSettings`: `KZ_SETTING(bool, favoritesTab, FavoritesTab, "experiments/favoritesTab", false)` and `KZ_SETTING(bool, hideAllTab, HideAllTab, "experiments/hideAllTab", false)`.
- `Theme.homeCategories(favorites: bool, hideAll: bool): var` returning `[{k, t}]`: `all` unless `hideAll`, `favorites` ("Favorites") if `favorites`, then `Theme.categories`.

- [ ] **Step 1: Failing tests** in `tst_theme.qml`: `test_homeCategoriesDefault` (keys `["all","movies","shows","other"]`), `test_homeCategoriesFavoritesAfterAll` (`["all","favorites","movies","shows","other"]`), `test_homeCategoriesHideAll` (`["movies","shows","other"]`), `test_homeCategoriesBoth` (`["favorites","movies","shows","other"]`). Run → FAIL (function missing).
- [ ] **Step 2: Implement** `Theme.homeCategories` and the two `AppSettings` entries; add the `flask` icon to `IconData.qml` (Tabler: `M9 3l6 0 M10 9l4 0 M10 3v6l-4 11a.7 .7 0 0 0 .5 1h11a.7 .7 0 0 0 .5 -1l-4 -11v-6`). Add the two settings to the `SettingsStub` in `tests/tst_qml.cpp` only if a test needs them. Tests pass.
- [ ] **Step 3: Home.** `categories: Theme.homeCategories(settings.favoritesTab, settings.hideAllTab)`. `category` starts as `settings.homeCategory` when in the list, else `categories[0].k`. A `Connections` on `settings` (`onFavoritesTabChanged`, `onHideAllTabChanged`) runs: if the current category is not in the list, `category = categories[0].k` and `grid.currentIndex = 0`; then `home.refresh()`. "Browse all" (`card.type === "more"`) calls `enterBrowse(categories.some(c => c.k === "all") ? "all" : categories[0].k)`.
- [ ] **Step 4: Empty Favorites tab** in `LibraryGrid.qml`'s `gridEmpty`: when `category === "favorites"` and not filtered, `art: "heart"`, title `qsTr("No favorites yet")`, message `qsTr("Hold A on a title, then choose Add to favorites.")`.
- [ ] **Step 5: Settings** `experimentRows()` before `aboutRows()` in `rows`: header "Experiments" (icon `flask`, note `qsTr("These may change or go away")`); "Favorites tab" (toggle `settings.favoritesTab`, `defaultText: qsTr("Off")`, `changed: settings.favoritesTab`, detail "Adds a tab after All with the titles you marked as favorites."); "Hide All tab" (toggle `settings.hideAllTab`, detail "Home opens on the first tab that is left."). Actions flip the setting.
- [ ] **Step 6: Docs.** `DESIGN.md` Deliberate choices: "Experiments in Settings hold two switches, a Favorites tab after All and Hide All tab, to try before deciding; Search and Move to category are unchanged." `CHANGELOG.md` under Added.
- [ ] **Step 7: Verify.** All tests and `all_qmllint` (only the 10 known warnings), `scripts/check.sh format`. Offscreen run with `testdata/library/Movies` (a movie favorited first through the title menu is not scriptable: favorite it in the first run with `key Return; key Down` into the dialog, then `Add to favorites`), shots of Settings, Experiments and of Home with each switch on. Commit `feat(ui): Experiments in Settings: a Favorites tab and hiding All`.
- [ ] **Step 8:** `./build.sh install` in the background; confirm `Installed.`
