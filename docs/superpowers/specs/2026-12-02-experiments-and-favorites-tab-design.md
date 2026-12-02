# Experiments section and a Favorites tab: design

## Intent

The user wants to try a Favorites tab on Home, after All, and to try Home without an All tab, before deciding whether
either stays. Experiments is a place in Settings for switches like these: things that may change or go away.

## Goals, non-goals, anti-goals

- Goals: two switches in a new Settings section, both off by default; the Home tabs follow them as soon as Home is
  shown again.
- Non-goals: Favorites in Search or in "Move to category" (it is a mark, not a category); a new sort or filter set;
  changing what All holds.
- Anti-goal: a state with no valid tab, or Home opening on a tab that is hidden.

## Constraints

- Settings are per device (`AppSettings`, `KZ_SETTING`). Whole pixels, `qsTr()`, compact QML.
- `DESIGN.md` "Deliberate choices" and `CHANGELOG.md` change in the same commit as the behaviour.
- Decided by the user: Favorites tab after All; a switch to hide All; both under an Experiments section.

## Approaches

| Approach | Trade-off | Result |
| --- | --- | --- |
| Favorites as a tab key `favorites` that `Library` collects by the card's favorite mark | Reuses grid, counts, options and the tab bar as they are | **Picked** |
| Favorites as a hidden Show filter preset on All | No new tab, but not a tab, and not what was asked | Dropped |

## Design

- Settings: section "Experiments" (new `flask` icon, note "These may change or go away") before About, with "Favorites
  tab" and "Hide All tab". Each is a switch, off by default, with a help line. They show the "Default: Off" mark when on.
- `AppSettings`: `favoritesTab` ("experiments/favoritesTab") and `hideAllTab` ("experiments/hideAllTab"), bools.
- `Library`: `collect()` and `gridCounts()` treat the key `favorites` as the cards whose `favorite` is true.
- `Theme.homeCategories(favorites, hideAll)` returns the tab list: All unless hidden, Favorites if on, then Movies,
  Series, Other.
- Home: `categories` follows the settings. The saved category falls back to the first tab when it is not in the list.
  When the list changes under Home, the current tab moves to the first one if it is gone, and the counts and grid reload.
- (call) Search and "Move to category" are unchanged.
- (call) "Browse all" at the end of the Home row opens "All", or Movies when All is hidden (changed by the user after
  review: the first tab could be an empty Favorites).
- (call) An empty Favorites tab shows a heart, "No favorites yet" and "Hold A on a title, then choose Add to favorites."
- (call) "Show, Favorites" in Sort and filter stays as it is.

## Left to the builder

Structure of the tests; the exact help text.

## Done when

Both switches work in the installed app, the tabs follow them without a restart, and the tests and checks pass.
