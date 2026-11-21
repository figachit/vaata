# [![KINAZALA: A fullscreen media library for the TV, driven by a gamepad or remote. Made for SteamOS, runs on any Linux with Flatpak.](.github/assets/banner.svg)](https://github.com/figachit/urban-octo-fiesta)

<div align="center">

[![VERSION: 0.1.0](.github/assets/pills/version.svg)](CHANGELOG.md)
[![LICENSE: GPL-3.0-or-later](.github/assets/pills/license.svg)](LICENSE)
![QT: 6.11](.github/assets/pills/qt.svg)

</div>

**A fullscreen media library for the TV, driven by a gamepad or remote. Made for SteamOS, runs on any Linux with Flatpak.**

Qt 6 / QML interface on **libmpv**, so every format mpv plays works, with VAAPI hardware decoding on the Deck.

## Contents

- [Install](#install)
- [Usage](#usage)
- [Caveats](#caveats)
- [Contributing](#contributing)
- [License](#license)

## Install

Kinazala is a per-user **Flatpak** (`org.kinazala.Kinazala`). It brings its own libraries and never touches the
read-only SteamOS system. Any Linux device with **Flatpak**, **git** and internet can build it.

### Build on the device

```sh
git clone https://github.com/figachit/urban-octo-fiesta.git kinazala
cd kinazala
./build.sh install
```

`build.sh install` adds the Flathub remote, installs the build tool and the KDE 6.11 SDK and runtime, builds mpv
and its dependencies, then builds Kinazala for the current user.

- The first build takes about 15 minutes on a Steam Deck. Later runs rebuild only Kinazala.
- It needs a few GB, mostly for the KDE SDK.
- With an SSH key on your GitHub account, clone `git@github.com:figachit/urban-octo-fiesta.git` instead.

### Build once, install elsewhere

```sh
./build.sh                  # writes kinazala.flatpak (or: ./build.sh ~/some/path.flatpak)
```

It prints the file's path, size, SHA-256 and git version. Copy the file to the other device:

```sh
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user kinazala.flatpak
```

This also downloads the KDE runtime (about 1 GB). A bundle runs only on the CPU architecture it was built on
(x86_64 for the Deck).

### After installing

- Start with `flatpak run org.kinazala.Kinazala`, or from the application menu.
- Settings and the library database are per device. To carry them over, copy `~/.var/app/org.kinazala.Kinazala/`
  before the first start. Library folder paths must exist on the new device.

### Add to Steam / Gaming Mode

1. In Desktop Mode, Steam → **Games → Add a Non-Steam Game to My Library…**, tick **Kinazala**.
2. Launch it once from Steam. Kinazala then copies its artwork into Steam for that shortcut (capsule, wide capsule,
   hero, logo at the bottom left of the hero). Steam shows it after its library refreshes. Artwork you set yourself
   is kept.
3. Switch to Gaming Mode and launch it. The default **Gamepad** layout works as is.

Artwork lives in `steam/` (`grid-portrait.png` 600×900, `header.png` 920×430, `hero.png` 3840×1240, `logo.png`,
`icon.png`). Set it by hand with right-click → Properties → Set custom artwork. `steam/generate.py` regenerates it.

## Usage

Start Kinazala from Steam in Gaming Mode, or with `flatpak run org.kinazala.Kinazala`. On the first start, open
Settings, add a library folder and enter a free TMDB API key. Kinazala then scans the folder, matches titles and
fetches posters. On Home, press A on a title to open it and A again to play.

## Caveats

- A `.flatpak` bundle runs only on the CPU architecture it was built on (x86_64 for the Deck).
- Matching, posters and summaries come from TMDB and need your own free API key (add it in the app's Settings).
- Library folders must exist on the device. Titles on an unplugged drive are hidden, not deleted, and come back with
  the drive.
- Controller, HDMI-CEC and playback behavior is checked by hand on the Deck. The automated tests cover the core
  logic, the input mappings and the QML helpers.

## Contributing

Pull requests go against the `next` branch. See [CONTRIBUTING.md](CONTRIBUTING.md) for the steps and what CI
checks, and [CONVENTIONS.md](CONVENTIONS.md) for the house rules.

## License

GPL-3.0-or-later © figachit. See [LICENSE](LICENSE). Third-party licenses (icons, sound effects) are in `licenses/`.
