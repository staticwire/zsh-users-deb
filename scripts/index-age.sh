#!/usr/bin/env bash
# Usage: index-age.sh <url>
# Prints the seconds since the archive at <url> was signed.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
url=$1
# shellcheck source=scripts/archive.sh
. "$root/scripts/archive.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch_index "$url" "$work"
date=$(sed -n 's/^Date: //p' "$work/Release")
echo $(($(date +%s) - $(date -d "$date" +%s)))
