#!/bin/sh
# Build Kinazala as a Flatpak and install it for the current user.
# First run downloads the KDE SDK and builds mpv (~15 min on a Steam Deck);
# later runs only rebuild Kinazala itself.
set -e
cd "$(dirname "$0")"

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y --noninteractive flathub org.flatpak.Builder org.kde.Sdk//6.11 org.kde.Platform//6.11

flatpak run org.flatpak.Builder --user --install --force-clean --ccache \
    --state-dir="$HOME/.cache/kinazala-fb" .flatpak-build org.kinazala.Kinazala.yml

echo
echo "Installed. Run with: flatpak run org.kinazala.Kinazala"
