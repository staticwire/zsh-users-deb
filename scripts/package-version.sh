#!/usr/bin/env bash
# Usage: package-version.sh <package> <clone> [<revision>], <clone> of the upstream or of this repository
# Prints the version, the commit it builds and the last commit of its recipe, separated by tabs.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
pkg=$1 clone=$2 revision=${3:-1}
recipe=$root/packages/$pkg

if [[ $(git -C "$root" rev-parse --is-shallow-repository) != false ]]; then
  echo "package-version.sh: $root is a shallow clone" >&2
  exit 1
fi

if [[ -f $recipe/native ]]; then
  read -ra paths <"$recipe/native"
  commit=$(git -C "$clone" log -1 --format=%H -- "${paths[@]}")
  if [[ -z $commit ]]; then
    echo "package-version.sh: no commit touches ${paths[*]} in $clone" >&2
    exit 1
  fi
  if (($(git -C "$clone" show -s --format=%ct "$commit") > $(date +%s))); then
    echo "package-version.sh: commit $commit is dated in the future" >&2
    exit 1
  fi
  version=$(TZ=UTC0 git -C "$clone" show -s --format=%cd --date=format-local:%Y.%m.%d.%H%M%S "$commit")
  printf '%s\t%s\t%s\n' "$version" "$commit" "$commit"
  exit 0
fi

paths=("packages/$pkg" scripts/build-deb.sh scripts/deb.sh scripts/lib.sh scripts/version.sh)
recipe_commit=$(git -C "$root" log -1 --format=%H -- "${paths[@]}")
version=$("$root/scripts/version.sh" "$clone" "$revision")
commit=$(git -C "$clone" rev-parse HEAD)
printf '%s\t%s\t%s\n' "$version" "$commit" "$recipe_commit"
