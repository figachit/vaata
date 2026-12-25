#!/usr/bin/env bash
# Runs the first-run setup in the real app and saves a screenshot of each screen in docs/setup-screens/.
#
# A fresh app: its own HOME and config in a temporary folder, the test library as ~/Videos, and a fake TMDB (scripts/fake-tmdb.py,
# reached through $VAATA_TMDB_BASE, a hook for this script only) that accepts the key "goodkey". A "phone" sends a wrong key
# and then the right one to the address the app prints. A second run on the same config shows that the setup is not offered
# again, and that Settings, About, "Run setup again" opens it, starting from what is set.
#
#   scripts/setup-shots.sh [path/to/vaata]      default: build/dev/vaata (needs testdata/library, see make-test-library.py)
set -euo pipefail
cd "$(dirname "$0")/.."
APP=${1:-build/dev/vaata}; APP=$(realpath "$APP")
OUT=docs/setup-screens
[ -d testdata/library ] || scripts/make-test-library.py
T=$(mktemp -d); trap '[ -f "$T/log2" ] && tail -5 "$T/log2"; kill $(jobs -p) 2>/dev/null || true; [ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/cfg" "$T/data" "$T/cache" "$OUT"; rm -f "$OUT"/*.png
ln -s "$PWD/testdata/library" "$T/home/Videos"
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
scripts/fake-tmdb.py "$PORT" & sleep 0.5

run() { # run SCRIPT LOG: the app on the temporary config
  (cd "$T" && env -u VAATA_TMDB_KEY HOME="$T/home" XDG_CONFIG_HOME="$T/cfg" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" \
     VAATA_TMDB_BASE="http://127.0.0.1:$PORT/3" QT_FORCE_STDERR_LOGGING=1 VAATA_PHONE_DEBUG=1 "$APP" --windowed --script "$1" >"$2" 2>&1)
}
S() { echo "shot $PWD/$OUT/$1.png"; }
# The phone: waits for the n-th address the app printed, then sends the form.
phone() { # phone N tmdb-key opensubtitles-key delay
  for _ in $(seq 100); do n=$(grep -c 'phone entry:' "$T/log1" 2>/dev/null) || n=0; [ "${n:-0}" -ge "$1" ] && break; sleep 0.2; done
  url=$(grep 'phone entry:' "$T/log1" | sed -n "${1}p" | sed 's/.*phone entry: //')
  sleep "$4"; curl -s -o /dev/null --data-urlencode "tmdb=$2" --data-urlencode "os=$3" "$url"
}
( phone 1 badkey "" 3; phone 2 goodkey "" 4; phone 3 "" subkey123 3 ) || true &
PHONE=$!

run "wait 2500; $(S 01-welcome); key Return; wait 1500; $(S 02-distance); key Down; key Return; wait 1500; $(S 03-folders); \
key Down; key Down; key Return; wait 400; $(S 03b-folders-ticked); key Down; key Down; key Return; wait 2000; $(S 04-tmdb-phone); \
wait 4000; $(S 05-tmdb-refused); wait 5000; $(S 06-tmdb-works); key Return; wait 1500; $(S 07-subs-phone); \
wait 6000; $(S 07b-subs-saved); key Return; wait 1500; $(S 08-done); key Return; wait 3000; $(S 09-home-after); quit" "$T/log1"
wait "$PHONE" || true; grep -c "phone entry:" "$T/log1" || true

run "wait 2500; $(S 10-second-start-home); key F3; wait 1200; $(S 11-settings); \
key PageDown; key PageDown; key PageDown; key PageDown; key PageDown; key PageDown; key PageDown; key PageDown; key PageDown; wait 600; $(S 12-settings-about); \
key Right; key Down; key Down; key Down; key Down; wait 400; $(S 13-run-setup-again-row); key Return; wait 1000; $(S 14-rerun-welcome); \
key Return; wait 1500; $(S 15-rerun-distance); key Down; key Return; wait 1500; $(S 16-rerun-folders); \
key Down; key Down; key Return; wait 1000; $(S 16b-rerun-browse); key Escape; wait 800; key Down; key Down; key Down; key Return; wait 1500; $(S 17-rerun-tmdb); \
key Up; key Return; wait 1500; $(S 18-rerun-tmdb-replace); key Return; wait 800; $(S 19-rerun-tmdb-typing); quit" "$T/log2"

for f in 01-welcome 02-distance 03-folders 03b-folders-ticked 04-tmdb-phone 05-tmdb-refused 06-tmdb-works 07-subs-phone 07b-subs-saved 08-done 09-home-after \
         10-second-start-home 11-settings 12-settings-about 13-run-setup-again-row 14-rerun-welcome 15-rerun-distance 16-rerun-folders \
         16b-rerun-browse 17-rerun-tmdb 18-rerun-tmdb-replace 19-rerun-tmdb-typing; do
  [ -s "$OUT/$f.png" ] || { echo "missing $f.png"; exit 1; }
done
echo "saved in $OUT"
