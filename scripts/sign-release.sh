#!/usr/bin/env bash
# scripts/sign-release.sh <version> <site folder>
# Signs the download in dist/ and writes the update files into <site folder>/flatpak. VAATA_SIGNING_KEY: see CONTRIBUTING.md.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?usage: sign-release.sh <version> <site folder>}
site=${2:?usage: sign-release.sh <version> <site folder>}
url=${VAATA_UPDATE_URL:-https://figachit.github.io/vaata/flatpak}
public=${VAATA_UPDATE_KEY:-packaging/updates.gpg}
file=dist/vaata-$version-x86_64.flatpak
[ -s "$file" ] || { echo "sign-release.sh: no $file" >&2; exit 1; }

work=$(mktemp -d)
export GNUPGHOME=$work/gpg
trap 'gpgconf --kill all; rm -rf "$work"' EXIT
mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --import <<<"${VAATA_SIGNING_KEY:-}"
key=$(gpg --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')
# Installed copies trust only this key: signed with another, they could never update again.
if [ -z "$key" ] || ! gpg --show-keys --with-colons "$public" | grep -q "^fpr:.*:$key:"; then
  echo "sign-release.sh: the signing key doesn't belong to $public" >&2
  exit 1
fi

repo=$work/repo
ostree init --repo="$repo" --mode=archive-z2
flatpak build-import-bundle --no-update-summary --gpg-sign="$key" "$repo" "$file"
flatpak build-update-repo --generate-static-deltas --gpg-sign="$key" "$repo"
flatpak build-bundle --repo-url="$url/repo" --gpg-keys="$public" \
  --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo "$repo" "$file" io.github.figachit.Vaata

if [[ $version == *-* ]] && git tag --list | grep -qxE 'v[0-9]+\.[0-9]+\.[0-9]+'; then
  echo "$version is a download only: updates are stable versions since the first one."
  exit
fi
mkdir -p "$site/flatpak"
cp -r "$repo" "$site/flatpak/repo"
echo "$version" > "$site/flatpak/version"
