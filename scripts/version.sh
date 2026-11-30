#!/usr/bin/env bash
# Usage: version.sh <clone> <revision>
# Prints the Debian version of the commit checked out in <clone>.
set -euo pipefail

src=$1 revision=$2

if [[ ! $revision =~ ^[1-9][0-9]*$ ]]; then
  echo "version.sh: revision '$revision' is not a number from 1" >&2
  exit 1
fi

name=$(git -C "$src" describe --tags --abbrev=0 HEAD)
tag=${name#v}
# Debian sorts 1.0~rc1 before 1.0, and 1.0-rc1 after it.
tag=${tag//-/\~}
if [[ ! $tag =~ ^[0-9][A-Za-z0-9.+~]*$ ]]; then
  echo "version.sh: tag '$tag' is not a Debian upstream version" >&2
  exit 1
fi

# Each new head of a branch has more commits since the tag than the one before.
count=$(git -C "$src" rev-list --count "refs/tags/$name..HEAD")
sha=$(git -C "$src" rev-parse --short=7 HEAD)

printf '%s+git%s.%s-%s\n' "$tag" "$count" "$sha" "$revision"
