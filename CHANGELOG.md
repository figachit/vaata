# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow
[Semantic Versioning](https://semver.org/).

Maintenance rule: every user-facing change lands an entry under `[Unreleased]` in the matching
category (**Added · Changed · Deprecated · Removed · Fixed · Security**), grouped one heading
per category. Cutting a release renames `[Unreleased]` to `[x.y.z] - YYYY-MM-DD`, bumps the
version manifest in the same commit, and opens a fresh `[Unreleased]`. A pulled release keeps
its section, tagged `[YANKED]` after the date. Pre-first-release there
are no dated version sections: per Keep a Changelog, version headings correspond to real tagged
releases, so unreleased work stays under `[Unreleased]` until the first tag is cut.

## [Unreleased]

### Added

- Docs standard: LICENSE (GPL-3.0-or-later), CHANGELOG, CONVENTIONS, a docs lint in CI, a generated README banner with version, license and Qt pills, and the `next` branch workflow in CONTRIBUTING.md.

### Changed

- Interface wording: errors now say what happened and what to do instead of showing system or tool messages, developer words (scan, metadata, cache, "Watch state") are gone, and the same idea has one name everywhere (update your library, Series, drive, saved images, sign in). Error dialogs close with Close instead of OK or Back, and the favorite button reads Add to favorites or Remove from favorites.
- The focused row in Settings, the player panels, the folder picker and Identify is now a faint fill with a light ring, not a solid white bar.
- In Settings, ◀ goes back to the categories instead of changing a value. A opens a row with a value for changing (the ring and arrows turn to the accent), ◀ ▶ change it, and A or B close it. A choice shown as segments needs no A: ◀ ▶ move through the options, and ◀ past the first goes back.
- README shortened to install, usage, caveats, contributing and license. The controls manual, settings, network share and HDMI-CEC how-tos and the development notes were removed (the development notes now live in `CLAUDE.md`).
