#!/usr/bin/env bash
# Usage: version.sh <clone>
# Prints the Debian version of the commit checked out in <clone>.
set -euo pipefail

src=$1

tag=$(git -C "$src" describe --tags --abbrev=0 HEAD)
tag=${tag#v}
# Debian sorts 1.0~rc1 before 1.0, and 1.0-rc1 after it.
tag=${tag//-/\~}
if [[ ! $tag =~ ^[0-9][A-Za-z0-9.+~]*$ ]]; then
  echo "version.sh: tag '$tag' is not a Debian upstream version" >&2
  exit 1
fi

date=$(TZ=UTC0 git -C "$src" show -s --format=%cd --date=format-local:%Y%m%d HEAD)
sha=$(git -C "$src" rev-parse --short=7 HEAD)

printf '%s+git%s.%s-1\n' "$tag" "$date" "$sha"
