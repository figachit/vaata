#!/bin/sh
# check-flatpak.sh <build folder> starts the app a Flatpak build just made and closes it again: a library or Qt module missing
# from the package shows only then. Runs on the runtime users have (not the SDK), without a screen or the network, and with
# an empty home, so it touches no library, settings or Steam folder.
set -eu
[ -d "${1:-}/files" ] || { echo "usage: check-flatpak.sh <flatpak build folder>" >&2; exit 2; }
home=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/vaata-start.XXXXXX")
trap 'rm -rf "$home"' EXIT

echo "Starting the built app..."
status=0
timeout 60 flatpak build --runtime --readonly --die-with-parent --unshare=network --nosocket=x11 --nosocket=wayland \
    --nofilesystem=host --nofilesystem=home --filesystem="$home" \
    --env=HOME="$home" --env=XDG_CONFIG_HOME="$home/config" --env=XDG_DATA_HOME="$home/data" --env=XDG_CACHE_HOME="$home/cache" \
    --env=QT_QPA_PLATFORM=offscreen --env=QT_FORCE_STDERR_LOGGING=1 \
    "$1" vaata --windowed --script "wait 3000; shot $home/window.png; quit" > "$home/log" 2>&1 || status=$?

# A page that fails to load, or an error in one, is only a message in the log.
if [ "$status" != 0 ] || [ ! -s "$home/window.png" ] \
    || grep -qE 'qrc:.*(Error|not installed|unavailable|not a type|Cannot )|cannot open shared object' "$home/log"; then
    cat "$home/log" >&2
    echo "The built app didn't start properly (exit code $status). Its output is above." >&2
    exit 1
fi
echo "The built app starts."
