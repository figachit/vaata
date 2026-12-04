# Favorites first, and the season's total: design

## Intent

Two small changes the user asked for: Favorites is where their own picks are, so it leads Home's tabs, but only when it
holds something; a season tab does not need "watched of all".

## Approaches

One sensible way: change Home's existing tab list and the season chip's count. Keeping the Experiments switch beside the
auto-hide was offered and not wanted: the tab only appears once there are favorites.

## Design

- Home's tabs: `Favorites · All · Movies · Series · Other`. Favorites shows only while at least one title is a favorite.
- The tab you were on goes with its last favorite: Home moves to All (Movies when All is hidden). A fresh start, or a
  remembered tab that is gone, opens All the same way. "Browse all titles" opens All.
- The "Favorites tab" switch and setting are removed. "Hide All tab" stays.
- A season tab's chip shows the season's episode count (`8`), with the amber `+2` cap when episodes are new. A watched
  season keeps its ✓. The show page's Favorites tab keeps its plain count.

## Non-goals

Movie parts (later). Show covers keep their badges and progress bar.
