# Conventions

House rules for building and maintaining this project. Numbered so reviews and commit
messages can cite a rule as §N. Sections are contiguous from §1: the hygiene lint reddens the
build on a gap or a duplicate.

## 1. What this project is (and is not)

This project is a fullscreen media library for the TV, made for SteamOS (including the Steam Deck's Gaming Mode) and shipped
as a per-user Flatpak that runs on any Linux with Flatpak. It scans folders of video files, matches them to TMDB, and plays them through libmpv with a gamepad and an
HDMI-CEC remote. It is not a media server (nothing is streamed to other devices), not a transcoder, and not a
downloader: it reads files you already have, and its only network calls are metadata, artwork, trailers and
subtitles.

## 2. Repository layout

| Directory | What belongs there |
| --- | --- |
| `src/core` | Scanner, filename parser, NFO reader, TMDB client, image cache, SQLite library (built as `kinazala_core`, shared with the tests) |
| `src/player` | The libmpv Qt Quick item and the trailer resolver |
| `src/input` | SDL3 gamepad, HDMI-CEC and key injection |
| `src/subs` | OpenSubtitles client |
| `qml/` | The interface. `Theme.qml` is the singleton for colors, sizes and fonts |
| `tests/` | Qt Test programs (`tst_*.cpp`) and Qt Quick Tests (`tests/qml/`) |
| `scripts/` | `check.sh` and the hooks behind it |
| `packaging/`, `org.kinazala.Kinazala.yml` | The Flatpak manifest and metadata |

`CLAUDE.md` holds the coding conventions (QML style, `tr()` for user text, database migrations, CI rules).

## 3. Writing voice

Dense, specific, honest. Tables for matrices, prose for reasoning. No marketing language: the
hygiene lint reddens the build on superlatives ("seamless", "world-class", "cutting-edge", …)
and on "simply" (if it were simple, the sentence would not need the word). No unexplained
acronyms on first use. American spelling.

**Writing profile (enterprise).** `.repo-standard.json` turns on the `enterprise` profile for every text file in
the repo (`"scan": "all"`). It has two rules. First, no em dash in any form: the character, its HTML escapes, or a
spaced en dash doing the same job. Rewrite the sentence instead of swapping in another mark. In code, write the
character as an escape (`\u2014`, `\x{2014}`) when a program genuinely needs it. Second, no filler or AI-writing
tell in markdown prose: `delve`, `utilize`, `leverage`, `in order to`, `worth noting`, `it should be noted`,
`needless to say`, `as you can see`, `furthermore`, `moreover`, `a wide range of`, `a variety of` and
`state-of-the-art`. Cut the word, or name the specific thing it stands in for. Quoted and backticked spans are
mentions, not uses, so a doc can name a banned term. Released CHANGELOG history is out of scope.

## 4. Versioning and releases

[Semantic versioning](https://semver.org/), with pre-releases first: `1.0.0-alpha.N`, then `1.0.0-beta.N`, then `1.0.0`. The label
lives in `CMakeLists.txt` (`KINAZALA_VERSION_STRING`; the metainfo file writes it as `1.0.0~alpha.N`). Every user-facing change lands a CHANGELOG entry
under `[Unreleased]` in the same PR. Cutting a release renames `[Unreleased]` to the dated
version, bumps the version manifest in the same commit, and opens a fresh `[Unreleased]`. The
lint holds the newest CHANGELOG version and the manifest in lockstep once a first release
exists. Commits follow [Conventional Commits](https://www.conventionalcommits.org/)
(`feat:` / `fix:` / `docs:` / `refactor:` / `test:` / `chore:`).

## 5. Project-meta docs standard (README / CHANGELOG / CONVENTIONS)

The top-level markdown is the repo's front matter, held to a fixed standard by the committed
`acceptance/test-repo-standard.mjs`: the build fails the moment it drifts. Grounded in the
published specs, not invented here:

- **CHANGELOG → [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/).** Under every
  version, the ONLY `###` subsections allowed are the six canonical change categories
  (**Added · Changed · Deprecated · Removed · Fixed · Security**), grouped one heading per
  category per version. `[Unreleased]` stays at the top; concrete versions are
  reverse-chronological, valid semver, newest matching the version manifest. A pulled release
  keeps its section, tagged `[YANKED]` after the date.
- **README → [standard-readme](https://github.com/RichardLitt/standard-readme).** Exactly one
  H1; a short description immediately after it (never a blockquote); **Install**, **Usage**,
  and **Contributing** sections; the **License** section LAST. Two house additions on top of
  the spec: the short description is a **bold tagline**, and a **Caveats**/limitations section
  is required (a standard that ships its limits).
- **CONVENTIONS.** This file's numbered `## N.` sections are contiguous from §1, with no gaps
  and no duplicates.
- **Counts are machine-verified, not trusted.** Any count claim declared in
  `.repo-standard.json` (e.g. "N standing tests") must equal the real repo fact wherever it
  appears, and cross-doc numbers must agree, so a forgotten count reddens the build instead of
  shipping a lie.
- **Voice (§3) extends here.** No marketing superlatives and no "simply" in any meta doc.
- **Stable meta files.** CONTRIBUTING exists and opens with an H1. SECURITY and CODE_OF_CONDUCT (the
  [Contributor Covenant](https://www.contributor-covenant.org/)) are not written yet: both need a contact address
  nobody has chosen, and they join the stable list in `.repo-standard.json` when they exist.
- **LICENSE is lint-governed too.** A license file exists at the repo root; when its text is a
  recognizable standard license, each JSON manifest the lint reads (the plugin manifest and
  package.json) that declares a license field, and the README's License section, must name the
  same id. What cannot be compared (an unrecognized text, or no manifest license field) is a
  loud named skip, never a silent pass.
- **A secrets file can never become trackable.** The ignore rules cover the whole `.env` family
  before any such file exists, because ignoring a path does nothing about one git already
  tracks, and no negation re-exposes anything but an example file. Declared build output stays
  out of the tree for the same reason: a diff full of generated artifacts is noise hiding
  signal. This is hygiene, not secret scanning; nothing reads file contents.
- **No shadowed meta files.** A governed doc exists in exactly one of `.github/`, the repo
  root, or `docs/`. For README and the community health files GitHub serves only the
  highest-precedence copy, and for every governed doc a second copy is drift the content
  checks cannot see.
- **No unfinished scaffolds.** No `TODO(scaffold)` marker and no unfilled double-braced
  template token survives in a governed doc: the lint reddens on either, so a half-written or
  hand-copied scaffold cannot pass CI while looking done.

**Generated artwork.** The README banner and pills in `.github/assets/` are generated, never drawn by hand. Edit
`.github/assets/manifest.json` and run `node .github/assets/generate.mjs` from the repo root, then commit both: a
hand-edited SVG is overwritten by the next run, and the lint fails when the artwork and the manifest disagree. Every
pill is re-read from a real file (version from `CMakeLists.txt`, license from the metainfo file, Qt from the Flatpak
manifest), so a pill goes stale loudly. The palette is a custom one taken by hand from `qml/Theme.qml`, which the lint
cannot re-read: when the theme colors change, update the manifest palette too.

The generator carries one local change: the root banner has no accent bar under the wordmark, which the stock generator
draws. A newer generator from the toolkit would bring the bar back; re-apply the change (delete the `rect` that fills
`url(#accent)` under the wordmark, in the root banner template) after any upgrade.

The lint is installed and updated by
[`repo-standard-toolkit`](https://github.com/runverdict/repo-standard-toolkit); this repo owns
the enforcement (the committed lint + CI), the plugin only regenerates it. Repo-specific scope
(which counts are checked, which docs are in play) lives in `.repo-standard.json`.
