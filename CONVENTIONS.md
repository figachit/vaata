# Conventions

House rules for building and maintaining this project. Numbered so reviews and commit
messages can cite a rule as §N. Sections are contiguous from §1, with no gaps and no duplicates.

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
| `tests/` | Qt Test programs (`tst_*.cpp`), Qt Quick Tests (`tests/qml/`), and Python tests of the workflows and repo scripts (`tests/repo/`) |
| `scripts/` | `lint.sh`, `test.sh` and `build.sh` (the release build), `check.sh` with the single checks, and the repo scripts (`setup-repo.sh`, `check-commits.sh`) |
| `packaging/`, `org.kinazala.Kinazala.yml` | The Flatpak manifest and metadata |

`AGENTS.md` holds the coding conventions (QML style, `tr()` for user text, database migrations, CI rules) and the
rules for AI agents; `CLAUDE.md` only imports it.

## 3. Writing voice

Dense, specific, honest. Tables for matrices, prose for reasoning. No marketing language: no
superlatives ("seamless", "world-class", "cutting-edge", …)
and no "simply" (if it were simple, the sentence would not need the word). No unexplained
acronyms on first use. American spelling.

**Writing profile.** Two rules for every text file in the repo. First, no em dash in any form: the character, its HTML escapes, or a
spaced en dash doing the same job. Rewrite the sentence instead of swapping in another mark. In code, write the
character as an escape (`\u2014`, `\x{2014}`) when a program genuinely needs it. Second, no filler or AI-writing
tell in markdown prose: `delve`, `utilize`, `leverage`, `in order to`, `worth noting`, `it should be noted`,
`needless to say`, `as you can see`, `furthermore`, `moreover`, `a wide range of`, `a variety of` and
`state-of-the-art`. Cut the word, or name the specific thing it stands in for. Quoted and backticked spans are
mentions, not uses, so a doc can name a banned term.

## 4. Versioning and releases

[Semantic versioning](https://semver.org/), with pre-releases first: `1.0.0-alpha.N`, then `1.0.0-beta.N`, then
`1.0.0`. Versions come only from git tags, which CI creates (semantic-release, `release.config.cjs`): the commit
titles since the last tag decide the next version (`feat` a minor, `fix`, `perf` and `revert` a patch, `!` a major).
A pre-release is cut by hand from `next`; every merge into `main` is a release. The build takes the version from the
tag (`scripts/build.sh <version>` passes it to CMake, which writes it into the app and the metainfo file as
`1.0.0~alpha.N`); any other build is `0.0.0-dev`, or the nearest tag plus the commits since. Nobody edits a version
or `CHANGELOG.md` by hand: the release notes are on the GitHub release, and the `guard` check refuses such a change.
Commits and pull request titles follow [Conventional Commits](https://www.conventionalcommits.org/); the steps are
in `CONTRIBUTING.md`.

## 5. Generated artwork

The README banner and pills in `.github/assets/` are generated, never drawn by hand. Edit
`.github/assets/manifest.json` and run `node .github/assets/generate.mjs` from the repo root, then commit both: a
hand-edited SVG is overwritten by the next run. Every pill is re-read from a real file (license from the metainfo
file, Qt from the Flatpak manifest), so `node .github/assets/generate.mjs --check` shows a stale one. The palette is a
custom one taken by hand from `qml/Theme.qml`: when the theme colors change, update the manifest palette too.

The generator carries one local change: the root banner has no accent bar under the wordmark, which the stock generator
draws. A newer generator from the toolkit would bring the bar back; re-apply the change (delete the `rect` that fills
`url(#accent)` under the wordmark, in the root banner template) after any upgrade.
