#!/usr/bin/env bash
# Usage: index-age.sh <url> [--allow-empty]
# Prints the seconds since the archive at <url> was signed, or "none" with --allow-empty when it has no archive.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
url=$1 allow_empty=${2:-}
# shellcheck source=scripts/archive.sh
. "$root/scripts/archive.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch_index "$url" "$work" "$allow_empty"
if [[ ! -f $work/Release ]]; then
  echo none
  exit 0
fi
date=$(sed -n 's/^Date: //p' "$work/Release")
echo $(($(date +%s) - $(date -d "$date" +%s)))
