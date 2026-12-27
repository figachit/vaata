# Vaata

[![LICENSE: GPL-3.0-or-later](.github/assets/pills/license.svg)](LICENSE)
![QT: 6.11](.github/assets/pills/qt.svg)

**A media library for the couch: pick with a controller, press play. Made for SteamOS, runs on any Linux with Flatpak.**

Qt 6 / QML interface on **libmpv**, so every format mpv plays works, with VAAPI hardware decoding on the Deck.

## Contents

- [Install](#install)
- [Usage](#usage)
- [Caveats](#caveats)
- [Contributing](#contributing)
- [License](#license)

## Install

The app is a per-user **Flatpak** (`io.github.figachit.Vaata`). It brings its own libraries and never touches the
read-only SteamOS system. It runs on any x86_64 Linux device with **Flatpak**.

1. On the Steam Deck, switch to Desktop Mode (Steam button, Power, Switch to Desktop).
2. Download the `.flatpak` file from the newest [release](https://github.com/figachit/vaata/releases).
3. Open the file. Discover shows the app: press **Install**. The first time it also downloads the KDE runtime (about 1 GB).
4. Start Vaata once in Desktop Mode, so setup can ask to allow updates. Then [add it to Steam](#add-to-steam--gaming-mode).

Without Discover: `flatpak install --user ./vaata-*.flatpak`.

### Updates

The app tells you on Home when there is a new version. Press **Update** in Settings, About, then close the app and open it again.
Discover and `flatpak update` work too.

### Build it yourself

Needs **Flatpak**, **git** and internet. A copy you build doesn't look for updates.
To work on the code, see [Set up a development machine](#set-up-a-development-machine).

```sh
git clone https://github.com/figachit/vaata.git
cd vaata
./build.sh install
```

`build.sh install` adds the Flathub remote, installs the build tool and the KDE 6.11 SDK and runtime, builds mpv
and its dependencies, then builds the app for the current user.

- The first build takes about 15 minutes on a Steam Deck. Later runs rebuild only the app.
- It needs a few GB, mostly for the KDE SDK.
- With an SSH key on your GitHub account, clone `git@github.com:figachit/vaata.git` instead.

### Build once, install elsewhere

```sh
./build.sh                  # writes vaata.flatpak (or: ./build.sh ~/some/path.flatpak)
```

It prints the file's path, size, SHA-256 and git version. Copy the file to the other device:

```sh
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user vaata.flatpak
```

This also downloads the KDE runtime (about 1 GB). A bundle runs only on the CPU architecture it was built on
(x86_64 for the Deck).

### After installing

- Start with `flatpak run io.github.figachit.Vaata`, or from the application menu.
- If the icon is blank after the first install, log out and back in: the desktop only finds it after a restart.
- Settings and the library database are per device. To carry them over, copy `~/.var/app/io.github.figachit.Vaata/`
  before the first start. Library folder paths must exist on the new device.

### Add to Steam / Gaming Mode

1. In Desktop Mode, Steam → **Games → Add a Non-Steam Game to My Library…**, tick the app in the list.
2. Launch it once from Steam. The app then copies its artwork into Steam for that shortcut (capsule, wide capsule,
   hero, logo in the middle of the hero). Steam shows it after its library refreshes. Artwork you set yourself
   is kept.
3. Switch to Gaming Mode and launch it. The default **Gamepad** layout works as is.
4. On a TV: open the app's page in Steam, then **Properties** and set **Game Resolution** to **Native**. Otherwise Steam can
   give the app a lower resolution than the TV has, and the picture looks soft.

Artwork lives in `steam/assets/` (`Capsule.png` 600×900, `Wide capsule.png` 920×430, `Hero.png` 3840×1240, `Logo.png`,
`Icon.png`). Set it by hand with right-click → Properties → Set custom artwork.

## Usage

Start the app from Steam in Gaming Mode, or with `flatpak run io.github.figachit.Vaata`. It needs a free TMDB API key (add it in Settings) to match titles and fetch posters.

The TMDB key can also come from the `VAATA_TMDB_KEY` environment variable. It is used only when the key in Settings is
empty. With it set, setup does not open on the first start, so add your folders in Settings. The OpenSubtitles key can
only be set in the app.

```sh
# One run
VAATA_TMDB_KEY=your_key flatpak run io.github.figachit.Vaata
# Every start, also from Steam (saved as plain text)
flatpak override --user --env=VAATA_TMDB_KEY=your_key io.github.figachit.Vaata
```

Setup and Settings can take a key from your phone with a QR code. If the page doesn't open on the phone, check that both are on
the same Wi-Fi, and that a firewall doesn't block TCP port 27480. The app listens on it only while the code is on screen.

```sh
# ufw (CachyOS and others)
sudo ufw allow 27480/tcp
# firewalld (Fedora, Bazzite and others)
sudo firewall-cmd --permanent --add-port=27480/tcp && sudo firewall-cmd --reload
```

To move to another device, or to be safe, use Settings, Backup: one file with your library, watch history and settings
(keys and the OpenSubtitles account are left out). For a bug report, save Settings, About, Problem report.

## Caveats

- A `.flatpak` bundle runs only on the CPU architecture it was built on (x86_64 for the Deck).
- Library folders must exist on the device. Titles on an unplugged drive are hidden, not deleted, and come back with
  the drive.
- Controller, HDMI-CEC and playback behavior is checked by hand on the Deck (`docs/deck-checklist.md`). The automated tests cover the core
  logic, the input mappings and the QML helpers.

## Contributing

### Set up a development machine

For working on the code. These are the Arch package names; other distributions need the same tools, with Qt 6.5 or
newer (CI and the Flatpak use 6.11).

1. Install the packages:

   ```sh
   sudo pacman -S --needed base-devel git cmake ninja ccache mold clang clazy nodejs python \
       qt6-base qt6-declarative qt6-multimedia mpv ffmpeg libglvnd libxkbcommon sdl3 yt-dlp flatpak
   ```

2. Install the pinned developer tools (clang-format, gcovr, lefthook) and the Git hooks. They go in a Python virtual
   environment, because Arch blocks `pip install` outside one.

   ```sh
   python -m venv ~/.venvs/vaata
   source ~/.venvs/vaata/bin/activate     # fish: source ~/.venvs/vaata/bin/activate.fish
   pip install -r requirements-dev.txt
   lefthook install
   ```

3. Build, test and run:

   ```sh
   cmake --preset dev
   cmake --build --preset dev
   ctest --preset dev
   ./build/dev/vaata --windowed
   ```

To try the app on files, make a dummy library of short test clips. It goes in `testdata/library`, which git ignores:

```sh
scripts/make-test-library.py
```

Then add its `Movies`, `TV`, `Mixed` and `Framing` folders in Settings. `Framing` holds clips of unusual shapes and with
black borders.

In a new shell, activate the environment again (step 2, second command) before you run the checks or commit, so that
the pinned versions are used.

### Send a change

Pull requests go against the `next` branch. See [CONTRIBUTING.md](CONTRIBUTING.md) for the steps and what CI
checks, and [CONVENTIONS.md](CONVENTIONS.md) for the house rules.

Releases are automated: the pull request titles (Conventional Commits) decide the version, and the release notes are
on the [GitHub releases](https://github.com/figachit/vaata/releases).

## License

GPL-3.0-or-later © figachit. See [LICENSE](LICENSE). Third-party licenses (icons, sound effects) are in `licenses/`.
