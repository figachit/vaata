#!/usr/bin/env bash
# build.sh <version> writes the release files into an empty dist/: the Flatpak bundle, built with that version.
# Releases are built locally for now (see release.yml). To install on this device, use ./build.sh install.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-}
num='(0|[1-9][0-9]*)'
id='(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)' # one prerelease identifier
semver="^$num\.$num\.$num(-$id(\.$id)*)?$"
if ! [[ $version =~ $semver ]]; then
  echo "usage: build.sh <semver, e.g. 1.2.0-alpha.3>; got '$version'" >&2
  exit 1
fi
rm -rf dist
mkdir dist
KINAZALA_VERSION=$version ./build.sh "dist/kinazala-$version-x86_64.flatpak"
