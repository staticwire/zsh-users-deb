#!/usr/bin/env bash
# Usage: fetch.sh <package> <full-sha|HEAD> <dir>
# Clones the upstream of <package> into <dir> at that commit.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
pkg=$1 commit=$2 dir=$3

if [[ $commit != HEAD && ! $commit =~ ^[0-9a-f]{40}$ ]]; then
  echo "fetch.sh: commit must be a full SHA or HEAD, got '$commit'" >&2
  exit 1
fi
upstream=$(<"$root/packages/$pkg/upstream")
# shellcheck source=scripts/archive.sh
. "$root/scripts/archive.sh"

clone --no-checkout "https://github.com/$upstream.git" "$dir"
git -C "$dir" -c advice.detachedHead=false checkout --quiet --detach "$commit"
git -C "$dir" rev-parse HEAD
