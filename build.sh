#!/bin/sh
# Build the app as a Flatpak.
#
#   ./build.sh                  single-file installer: vaata.flatpak in this folder
#   ./build.sh ~/out.flatpak    the same, written to the given path
#   ./build.sh install          build and install for the current user (no file)
#
# The version: VAATA_VERSION=1.2.0 (scripts/build.sh sets it for a release), else the nearest tag plus the
# commits since (1.0.0-alpha.1-4-gabc1234), else 0.0.0-dev.
#
# The first run downloads the KDE SDK and builds mpv (~15 min on a Steam
# Deck); later runs only rebuild the app itself.
#
# Install the file on another x86_64 Linux device with:
#   flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
#   flatpak install --user vaata.flatpak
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
state="$HOME/.cache/vaata-fb"
out=.flatpak-build
repo=repo
[ "$(stat -c %d .)" = "$(stat -c %d "$HOME")" ] || state="$PWD/.flatpak-builder"
# FUSE refuses to mount on NTFS (the kernel's ntfs3 driver), and exFAT and FAT
# have no links: from such a drive everything is built in the home folder.
case "$(stat -f -c %t .)" in
    7366746e | 2011bab0 | 4d44)
        state="$HOME/.cache/vaata-fb"
        out="$HOME/.cache/vaata-fb-build"
        repo="$HOME/.cache/vaata-fb-repo" ;;
esac

version=${VAATA_VERSION:-$(git describe --tags --match 'v[0-9]*' 2>/dev/null | sed 's/^v//')}
manifest=io.github.figachit.Vaata.yml
if [ -n "$version" ]; then
    # The same manifest with the version added to the app's CMake options. It stays next to the original, because
    # the app's source path (.) is relative to the manifest.
    manifest=.flatpak-version.yml
    awk -v v="$version" '{ print } /- -DCMAKE_BUILD_TYPE=RelWithDebInfo/ { sub(/-.*/, ""); print $0 "- -DVAATA_VERSION_STRING=" v }' \
        io.github.figachit.Vaata.yml > "$manifest"
    grep -q "DVAATA_VERSION_STRING=$version" "$manifest" || { echo "Could not add the version to the manifest" >&2; exit 1; }
fi

build() {
    flatpak run org.flatpak.Builder --user --force-clean --ccache --disable-updates \
        --state-dir="$state" "$@" "$out" "$manifest"
}

if [ "$1" = install ]; then
    # Installed straight from the build, without making a file first.
    build --install
    echo
    echo "Installed. Run with: flatpak run io.github.figachit.Vaata"
    exit 0
fi

OUT="${1:-vaata.flatpak}"
# Into a local repo, then one file that knows where to get the runtime.
build --repo="$repo"
scripts/check-flatpak.sh "$out"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
    "$repo" "$OUT" io.github.figachit.Vaata

echo
echo "Bundle: $(realpath "$OUT") ($(du -h "$OUT" | cut -f1))"
echo "SHA-256: $(sha256sum "$OUT" | cut -d' ' -f1)"
echo "Version: ${version:-0.0.0-dev} ($(git describe --always --dirty 2>/dev/null || echo unknown))"
