#!/usr/bin/env bash
# Usage: index.sh <site>, in the build image
# Writes Packages, Packages.gz and Release of the flat archive in <site>.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$1"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

rm -f Packages Packages.gz Release InRelease
apt-ftparchive -c "$root/apt-ftparchive.conf" packages pool >Packages
gzip -9nk Packages
# Written elsewhere first: release hashes any file named Release in the directory.
apt-ftparchive -c "$root/apt-ftparchive.conf" release . >"$work/Release"
mv "$work/Release" Release
cat Release
