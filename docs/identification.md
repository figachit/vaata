# How Vaata identifies titles

The code is in `src/core`: `Scanner`, `FilenameParser`, `MatchScore` and `Library`.

## 1. Movie or episode

Each video file is one item, a movie or an episode. The type of its library folder decides first: **Movies** never makes
episodes, **TV shows** makes only episodes. With **Auto** and **Other**, a file is an episode when:

| Rule | Example |
|---|---|
| Its name has a season and episode | `Show.S01E02`, `1x02`, `Season 1 Episode 2` |
| Its name has an episode, and it is not at the top of the library folder | `Show/Show - 05.mkv` |
| It is in a season folder | `Show/Season 2/03.mkv` |
| It is in a numbered collection: 3 or more files, 80% of them starting with different numbers | `001_The.Pink.Phink.avi` |

- **A folder called `Movies` or `TV Shows`** (also `Films`, `TV`, `Series` and the Russian and Ukrainian names) breaks a
  tie. Under `Movies` only a season makes an episode. Under `TV Shows` everything is an episode, unless its name has a
  year.
- **Parts are always movies:** `CD2`, `Disc 2`, `Part 2`, a folder per disc, or 2 to 4 files with the same title and a
  year, numbered from 1 or lettered. The year tells them from a short series.
- **Discs:** a `VIDEO_TS` or `BDMV` folder is one movie, or an episode when it is named like one.
- **One file can hold several episodes** (`S01E01-03`), and one episode can be split (`S01E01a`, `S01E01b`).
- **Episodes** form a show by their folder, or by title when they are loose in the library folder.
- **Skipped:** samples under 300 MB, extras and trailers, folders with `.nomedia`, and a NAS's own folders.

Parts in the same folder that match the same TMDB film are shown as one film. Parts that match different films (Kill
Bill Vol. 1 and 2) stay apart.

## 2. The title in the name

- Dots and underscores become spaces. Leading `[Group]` tags, site names and release credits go.
- The title ends at an episode marker, the year, a part, a release tag (`1080p`, `BluRay`), a file size or a bracket.
- The year is the last likely one that isn't at the start: `2001 A Space Odyssey 1968`.
- Tags that are also words (`Limited`, `Extended`) only count after the year: `The Darjeeling Limited (2007)`.
- A movie in its own folder takes the folder's title and year when the folder has a year.

## 3. Looking it up

An `.nfo` file beside the video wins, and TMDB only fills in what is missing. Without one, TMDB is searched until a
result is sure enough:

1. the title with its year, then without it;
2. other titles from brackets;
3. the names of the file and its folder;
4. for a disc, the title stored on it;
5. for Russian and Ukrainian names in Latin letters, the Cyrillic spelling.

### The score

| Part | Points |
|---|---|
| Title: the same | 60 |
| Title: the same but for accents, spaces or how a number is written | 58 |
| Title: otherwise | up to 54, by the share of words in common |
| Year: the same / one off / the file has none / different | +30 / +20 / +10 / -10 |
| First / second in TMDB's results | +10 / +5 |

A result needs **70**. Below that the title stays unidentified, with its cleaned file name. Popularity only breaks ties.
Examples are in `tests/tst_matchscore.cpp`.

**A title without its subtitle** ("Borat") is taken when nothing scores enough, the file has the year, and exactly one
film of that year fits.

**The length** is checked when the name has no year and no release tags, so a two-minute `Heat.mp4` doesn't become the
film. A film more than twice as long as the file is turned down, and the next one of the same name is tried.

## 4. When nothing is sure enough

- Named like a film (a year or release tags): it stays under **Movies**, to identify by hand.
- Otherwise it is probably a home video and goes under **Other**, unless it is under a `Movies` folder.

## 5. What the user can change

- **Identify** picks a match or keeps a typed title. Rescans leave it alone.
- **Identify a series as a movie** makes its files movies, and keeps their watch state.
- **Move to category** only changes the tab a title is under.
- **Settings, Titles and artwork:** "Find missing matches" looks up unidentified titles again, "Refresh all titles"
  fetches everything again. Matches made by hand stay.
