#!/bin/sh
# Build the app as a Flatpak.
#
#   ./build.sh                  single-file installer: kinazala.flatpak in this folder
#   ./build.sh ~/out.flatpak    the same, written to the given path
#   ./build.sh install          build and install for the current user (no file)
#
# The first run downloads the KDE SDK and builds mpv (~15 min on a Steam
# Deck); later runs only rebuild the app itself.
#
# Install the file on another x86_64 Linux device with:
#   flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
#   flatpak install --user kinazala.flatpak
# (Flatpak fetches the KDE runtime from Flathub on first install.)
set -e
cd "$(dirname "$0")"

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y --noninteractive flathub org.flatpak.Builder org.kde.Sdk//6.11 org.kde.Platform//6.11

# --disable-updates: reuse sources already downloaded (all are pinned to tags),
# so a later build works even when a source server is down. Extra options
# say where the result goes.
# flatpak-builder needs its cache on the same filesystem as the build, so a
# project on another drive (an SD card) keeps the cache inside itself.
state="$HOME/.cache/kinazala-fb"
out=.flatpak-build
repo=repo
[ "$(stat -c %d .)" = "$(stat -c %d "$HOME")" ] || state="$PWD/.flatpak-builder"
# FUSE refuses to mount on NTFS (the kernel's ntfs3 driver), and exFAT and FAT
# have no links: from such a drive everything is built in the home folder.
case "$(stat -f -c %t .)" in
    7366746e | 2011bab0 | 4d44)
        state="$HOME/.cache/kinazala-fb"
        out="$HOME/.cache/kinazala-fb-build"
        repo="$HOME/.cache/kinazala-fb-repo" ;;
esac

build() {
    flatpak run org.flatpak.Builder --user --force-clean --ccache --disable-updates \
        --state-dir="$state" "$@" "$out" org.kinazala.Kinazala.yml
}

if [ "$1" = install ]; then
    # Installed straight from the build, without making a file first.
    build --install
    echo
    echo "Installed. Run with: flatpak run org.kinazala.Kinazala"
    exit 0
fi

OUT="${1:-kinazala.flatpak}"
# Into a local repo, then one file that knows where to get the runtime.
build --repo="$repo"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
    "$repo" "$OUT" org.kinazala.Kinazala

echo
echo "Bundle: $(realpath "$OUT") ($(du -h "$OUT" | cut -f1))"
echo "SHA-256: $(sha256sum "$OUT" | cut -d' ' -f1)"
echo "Version: $(git describe --always --dirty 2>/dev/null || echo unknown)"
