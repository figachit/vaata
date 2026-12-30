# Vaata

[![LICENSE: GPL-3.0-or-later](.github/assets/pills/license.svg)](LICENSE)
![QT: 6.11](.github/assets/pills/qt.svg)

**A media library for the couch: pick with a controller, press play. Made for SteamOS, runs on any Linux with Flatpak.**

It shows your own movies and series with artwork from TMDB and plays them with **libmpv**. It doesn't download films or
stream them to other devices.

![Home, with First Blood selected](.github/assets/screenshots/home.png)

| Movies | Movie page |
|---|---|
| ![Movie posters in a grid](.github/assets/screenshots/movies.png) | ![Page of Fantastic Mr. Fox](.github/assets/screenshots/movie-page.png) |
| **Series page** | **Player** |
| ![Page of Severance with its episodes](.github/assets/screenshots/series-page.png) | ![First Blood playing, with the controls shown](.github/assets/screenshots/player.png) |

## Install

For x86_64 devices.

1. On the Steam Deck, switch to Desktop Mode.
2. Download the `.flatpak` file from the newest [release](https://github.com/figachit/vaata/releases).
3. Open the file and press **Install**. The first time this also downloads the KDE runtime (about 1 GB). Without
   Discover: `flatpak install --user ./vaata-*.flatpak`.
4. Start Vaata once in Desktop Mode, so setup can ask to allow updates.

If the icon is blank, log out and back in.

**Updates:** Home tells you when there is a new version. Press **Update** in Settings, About, then open the app again.
Discover and `flatpak update` work too.

### Add to Steam

1. In Desktop Mode, in Steam: **Games**, **Add a Non-Steam Game to My Library**, then tick Vaata.
2. Start it once from Steam. It adds its own artwork, and keeps any you set yourself.
3. Start it in Gaming Mode. The default **Gamepad** layout works.
4. On a TV, set **Game Resolution** to **Native** in the app's **Properties** in Steam. Otherwise the picture can look
   soft.

## Usage

Vaata needs a free TMDB API key to match titles and fetch artwork. Add it in setup or in Settings.

**Key from your phone:** scan the QR code. If the page doesn't open, check that both devices are on the same Wi-Fi and
that the firewall allows TCP port 27480:

```sh
sudo ufw allow 27480/tcp                                                               # ufw (CachyOS)
sudo firewall-cmd --permanent --add-port=27480/tcp && sudo firewall-cmd --reload       # firewalld (Fedora, Bazzite)
```

**Key from the environment:** `VAATA_TMDB_KEY` is used when the key in Settings is empty. Setup then doesn't open, so
add your folders in Settings. To set it for every start (saved as plain text):

```sh
flatpak override --user --env=VAATA_TMDB_KEY=your_key io.github.figachit.Vaata
```

**Another device:** Settings, Backup saves your library, watch history and settings in one file, without keys and
passwords. The library folders must have the same paths there.

**A drive that is unplugged** hides its titles. They come back with it.

**Media keys, the KDE panel and KDE Connect** on a phone can play, pause and seek while a video plays.

**Reporting a bug:** add the file from Settings, About, Problem report.

## Build it yourself

Needs Flatpak, git and a few GB. The first build takes about 15 minutes on a Steam Deck. A copy you build doesn't look
for updates.

```sh
git clone https://github.com/figachit/vaata.git
cd vaata
./build.sh install      # build and install on this device
./build.sh              # or write vaata.flatpak, to install on another device
```

The other device needs Flathub for the KDE runtime:

```sh
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user vaata.flatpak
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

### Set up a development machine

Package names are for Arch. Other distributions need the same tools, with Qt 6.5 or newer (CI and the Flatpak use 6.11).

```sh
sudo pacman -S --needed base-devel git cmake ninja ccache mold clang clazy nodejs python \
    qt6-base qt6-declarative qt6-multimedia mpv ffmpeg libglvnd libxkbcommon sdl3 yt-dlp flatpak

# The pinned tools and the Git hooks
python -m venv ~/.venvs/vaata
source ~/.venvs/vaata/bin/activate     # fish: activate.fish. Again in every new shell.
pip install -r requirements-dev.txt
lefthook install

# Build, test, run
cmake --preset dev
cmake --build --preset dev
ctest --preset dev
./build/dev/vaata --windowed
```

`scripts/make-test-library.py` makes a library of short test clips in `testdata/library`. Add its folders in Settings.

## License

GPL-3.0-or-later, see [LICENSE](LICENSE). Third-party licenses are in `licenses/`.
