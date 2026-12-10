#!/usr/bin/env bash
# Usage: index.sh <site>, in the build image
# Writes Packages, Packages.gz and Release of the flat archive in <site>, with copies of the first two under by-hash/.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/archive.sh
. "$root/scripts/archive.sh"
cd "$1"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

rm -f Packages Packages.gz Release InRelease
apt-ftparchive -c "$root/apt-ftparchive.conf" packages pool >Packages
gzip -9nk Packages
by_hash Packages .
by_hash Packages.gz .
apt-ftparchive -c "$root/apt-ftparchive.conf" release . >"$work/Release"
mv "$work/Release" Release
cat Release
