#!/bin/sh
# Build a single-file installer (kinazala.flatpak) for other devices.
#
#   ./make-bundle.sh            -> kinazala.flatpak in this folder
#   ./make-bundle.sh ~/out.flatpak
#
# Install it on another x86_64 Linux device with:
#   flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
#   flatpak install --user kinazala.flatpak
# (Flatpak fetches the KDE runtime from Flathub on first install.)
set -e
cd "$(dirname "$0")"
OUT="${1:-kinazala.flatpak}"

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y --noninteractive flathub org.flatpak.Builder org.kde.Sdk//6.11 org.kde.Platform//6.11

# Build into a local repo (reusing downloaded sources and the compiler cache),
# then export one file that knows where to get the runtime.
flatpak run org.flatpak.Builder --user --force-clean --ccache --disable-updates --repo=repo \
    --state-dir="$HOME/.cache/kinazala-fb" .flatpak-build org.kinazala.Kinazala.yml
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
    repo "$OUT" org.kinazala.Kinazala

echo
echo "Bundle: $(realpath "$OUT") ($(du -h "$OUT" | cut -f1))"
echo "SHA-256: $(sha256sum "$OUT" | cut -d' ' -f1)"
echo "Version: $(git describe --always --dirty 2>/dev/null || echo unknown)"
