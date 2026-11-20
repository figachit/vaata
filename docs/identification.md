# How Kinazala identifies titles

From a file on disk to a title with a poster: what the scan decides, how a TMDB result is chosen, how sure it
has to be, and what the user can override. Code: `src/core/Scanner.cpp`, `src/core/FilenameParser.cpp`,
`src/core/MatchScore.cpp`, `src/core/Library.cpp` (`applyScan`, `processMovie`, `processShow`,
`searchChain`, `bestMatch`, `convertToMovies`).

## 1. Movie or episode (the scan)

Every video file becomes one item, either a **movie** or an **episode** of a show. Samples (`sample` in the
name, under 300 MB), extras folders (`Extras`, `Featurettes`, `Trailers`, …) and removed paths are skipped.
`VIDEO_TS` / `BDMV` folders are one movie.

The library folder's type comes first: **Movies** never makes episodes, **TV shows** makes everything an
episode. For **Auto** (and **Other**), a file is an episode when:

| Rule | Example |
|---|---|
| An episode marker with a season | `Show.S01E02`, `1x02`, `Season 1 Episode 2` |
| An episode marker outside the library folder's top level | `Show/Show - 05.mkv`, `Show/Ep 5.mkv` |
| It sits in a season folder | `Show/Season 2/03.mkv`, `Show.S02.1080p/…` |
| A **numbered collection**: 3+ files in a folder, 80%+ of them starting with distinct numbers | `001_The.Pink.Phink.avi` |

and a movie otherwise. Two kinds of file are **always movies**, never episodes (in Auto and Movies folders):

- **Parts with a part token:** `CD2`, `Disc 2`, `Part 2`, `Pt.2`, `Часть 2`. `CD` / `Disc` / `Pt` end the title;
  `Part N` stays in it, because real titles have it ("Harry Potter and the Deathly Hallows Part 1").
- **Numbered parts of one film:** 2 to 4 files with the same title numbered 1..n (`Title - 1`, `Title - 2`, or
  just `1.avi`, `2.avi` in `Title (2004)/`), with a year in the names or the folder. The year is what tells them
  from a short anime season (`Show - 01`, `Show - 02`), which rarely has one.

Each file is still its own item, with its part number. On top of that, parts are grouped into **one film**
when they sit in the same folder and match the **same TMDB film** (or, unidentified, have the same title and
year). Such a film shows as one card ("1954 · 2 parts"); its page lists the parts in a strip like episodes
(without season tabs); Play continues with the part under way; when a part ends, the up-next card offers the
next ("UP NEXT · PART 2"); progress counts finished parts whole; it's watched when every part is. Whole-film
actions (watched, favourite, hide, category, identify, remove) apply to all parts; a part tile's own menu marks
just that part. Parts that match *different* TMDB films (Kill Bill Vol. 1 and 2, Deathly Hallows Part 1 and
2) stay separate titles.

Episodes are grouped into a show by their folder (climbing out of season folders), or by title when they sit
loose in the library folder.

## 2. The title in the name

`FilenameParser::parse` turns a release name into a title and year:

- Dots and underscores become spaces; leading `[Group]` tags and `_by.Releaser` credits go.
- The title ends at the first of: an episode marker, the release year (the last plausible one that isn't the
  very start, so `2001 A Space Odyssey 1968` keeps its title), a part token (see above), release tags
  (`1080p`, `BluRay`, `x264`, `WEB-DL`, `DTS`, `RUS`, …), a file size, or a bracket after the title.
- `release` is set when the name has release tags or a year: it is named like a film or an episode rather
  than a home video (`VID_20230514_181203.mp4`).
- A movie in its own folder takes the folder's title and year when the folder has a year
  (`Heat (1995)/heat.1080p.mkv` → "Heat", 1995).

## 3. Local metadata first

An `.nfo` file next to the video (Kodi style) wins: its title, year, plot, rating, genres and TMDB id are used,
and TMDB is only asked for what's missing (artwork, a trailer).

## 4. Looking it up on TMDB

Without an NFO, the item is searched on TMDB (movies for movies, TV for shows) with a list of queries, tried
in order until one gives a **confident** result (`matchQueries`):

1. the parsed title with its year, then without it (release years are often off by one);
2. alternate titles from brackets (`Noroi [Проклятие] (2005)` → "Проклятие");
3. the file's and folder's own names, parsed again;
4. for transliterated Russian/Ukrainian names, the Cyrillic spelling (`Na pososhok` → "На посошок").

### The confidence score

Each result gets a score from 0 to 100 (`MatchScore::score`), comparing it with what the file names:

| Part | Points |
|---|---|
| **Title**: the better of the result's title and original title, normalised (case, punctuation, a leading "The/A/An"). Equal: 60. Otherwise 60 × 0.9 × the share of words in common. | 0–60 |
| **Year**: equal to the file's year | +30 |
| one year off (festival vs. release year) | +20 |
| the file has no year (no evidence either way) | +10 |
| a different year | −10 |
| **TMDB's ranking**: first result +10, second +5 | 0–10 |

Popularity only breaks ties between equal scores. Every retry is scored against the year the file names,
even when it searched without it, so a remake with the same title doesn't slip through.

### The threshold: 70

A result is taken only when it scores **70 or more**. There is no "maybe": either the title is identified, or
it stays unidentified and shows its cleaned file name, without a poster, for the user to Identify.

| File says | Result | Score | Taken |
|---|---|---|---|
| Heat (1995) | Heat (1995), first | 100 | yes |
| Gilda (no year) | Gilda (1946), first | 80 | yes |
| Golod (2008) | Hunger, original title "Golod" (2008) | 100 | yes |
| Black Bear (2021) | Black Bear (2020) | 90 | yes |
| Innocents (2021) | The Innocents (2021) | 100 | yes |
| Solaris (1972) | Solaris (2002), first | 60 | no: the 1972 film scores 95 |
| Smiley Face (2007) | Face/Off (1997), first | 18 | no |
| VID 20230514 181203 | Vid (2019) | 38 | no |

These cases are tests: `tests/tst_matchscore.cpp`.

## 5. When nothing is sure enough

The item is marked unmatched. Where it goes depends on how it is named:

- **Named like a film** (a year, or release tags, in the file or its folder): it stays under **Movies**,
  unidentified, for the user to Identify. TMDB probably just doesn't know it under that name.
- **Not named like a film** (no year and no release tags in the file name, no year in its folder's:
  `VID_20230514_181203.mp4`, `birthday clip.mp4`): it is probably a home video or a clip, and goes under
  **Other**. This is worked out from the name each time, not stored, and doesn't need TMDB (it applies offline
  and without a key too): identifying it, naming it by hand, or making it a movie from a show brings it back to
  Movies, and a category set by hand always wins.

## 6. What the user can override

- **Identify** (title menu, or the title page's button for unidentified titles): type or pick an original
  name, search, and choose a result; or keep the typed text as the title without a match. Both lock the item,
  so a rescan or Re-identify all keeps it.
- **Search as Movie** (Identify, for a show): when a "show" is really a film, often one in parts, choosing a
  movie result makes each of its files a **movie** matched to that film (`convertToMovies`). Watch state,
  favourite and hidden are kept, and the files stay movies on rescans (`kind_lock`).
- **Move to category → Movies** (for a show) offers the same: make its files movies (looked up again as
  movies), or only list the show under Movies.
- **Move to category** otherwise just picks the tab a title is listed under; it doesn't change what it is.
- **Change artwork** picks among TMDB's posters and backdrops, and survives re-identifying.

## 7. Settings and maintenance

- Settings → Metadata → **Identify unmatched titles**: looks up every unmatched title again (after adding a
  key, or when TMDB has learnt new titles).
- **Re-identify all titles**: fetches everything again; titles identified by hand keep their match.
- Without a TMDB key, nothing is looked up: titles show their cleaned names.
