#!/bin/sh
# ./build.sh                  single-file installer: vaata.flatpak in this folder
# ./build.sh ~/out.flatpak    the same, written to the given path
# ./build.sh install          build and install for the current user
set -e
cd "$(dirname "$0")"

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y --noninteractive flathub org.flatpak.Builder org.kde.Sdk//6.11 org.kde.Platform//6.11

# --disable-updates: the sources are pinned, so a build works with a source server down. flatpak-builder needs its
# cache on the build's own filesystem.
state="$HOME/.cache/vaata-fb"
out=.flatpak-build
repo=repo
[ "$(stat -c %d .)" = "$(stat -c %d "$HOME")" ] || state="$PWD/.flatpak-builder"
# FUSE can't mount on NTFS, and exFAT and FAT have no links: build in the home folder.
case "$(stat -f -c %t .)" in
    7366746e | 2011bab0 | 4d44)
        state="$HOME/.cache/vaata-fb"
        out="$HOME/.cache/vaata-fb-build"
        repo="$HOME/.cache/vaata-fb-repo" ;;
esac

version=${VAATA_VERSION:-$(git describe --tags --match 'v[0-9]*' 2>/dev/null | sed 's/^v//')}
manifest=io.github.figachit.Vaata.yml
if [ -n "$version" ]; then
    # Next to the original: the app's source path (.) is relative to it.
    manifest=.flatpak-version.yml
    awk -v v="$version" -v u="${VAATA_UPDATE_URL:-}" '{ print } /- -DCMAKE_BUILD_TYPE=RelWithDebInfo/ { sub(/-.*/, "")
        print $0 "- -DVAATA_VERSION_STRING=" v; if (u) print $0 "- -DVAATA_UPDATE_URL=" u }' \
        io.github.figachit.Vaata.yml > "$manifest"
    grep -q "DVAATA_VERSION_STRING=$version" "$manifest" || { echo "Could not add the version to the manifest" >&2; exit 1; }
fi

# GitHub's machines can't mount rofiles-fuse.
build() {
    flatpak run org.flatpak.Builder --user --force-clean --ccache --disable-updates ${CI:+--disable-rofiles-fuse} \
        --state-dir="$state" "$@" "$out" "$manifest"
}

if [ "$1" = install ]; then
    build --install
    echo
    echo "Installed. Run with: flatpak run io.github.figachit.Vaata"
    exit 0
fi

OUT="${1:-vaata.flatpak}"
build --repo="$repo"
scripts/check-flatpak.sh "$out"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
    "$repo" "$OUT" io.github.figachit.Vaata

echo
echo "Bundle: $(realpath "$OUT") ($(du -h "$OUT" | cut -f1))"
echo "SHA-256: $(sha256sum "$OUT" | cut -d' ' -f1)"
echo "Version: ${version:-0.0.0-dev} ($(git describe --always --dirty 2>/dev/null || echo unknown))"
