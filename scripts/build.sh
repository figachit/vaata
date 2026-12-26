#!/usr/bin/env bash
# scripts/build.sh <version>    the release files into dist/ (./build.sh install: on this device)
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
VAATA_VERSION=$version ./build.sh "dist/vaata-$version-x86_64.flatpak"
