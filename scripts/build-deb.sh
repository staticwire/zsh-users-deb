#!/usr/bin/env bash
# Usage: build-deb.sh <package> <clone> <outdir> [<extra>], with the Debian revision in REVISION, 1 by default
# Builds the .deb of the commit in <clone>; build.sh runs it in the build image.
set -euo pipefail
umask 022

root=$(cd "$(dirname "$0")/.." && pwd)
pkg=$1 clone=$2 out=$3 extra=${4:-} revision=${REVISION:-1}
recipe=$root/packages/$pkg
if [[ ! -f $recipe/control || ! -f $recipe/install.sh ]]; then
  echo "build-deb.sh: no recipe for $pkg" >&2
  exit 1
fi
# shellcheck source=scripts/deb.sh
. "$root/scripts/deb.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dest=$work/root
doc=$dest/usr/share/doc/$pkg
mkdir -p "$dest/DEBIAN"

info=$("$root/scripts/package-version.sh" "$pkg" "$clone" "$revision")
IFS=$'\t' read -r version commit recipe_commit <<<"$info"
if [[ -f $recipe/native ]]; then
  # Native packages come from this repository, and <clone> is a checkout of it.
  upstream=staticwire/zsh-users-deb
  changelog=changelog.gz
  mkdir "$work/src"
  git -C "$clone" archive "$commit" | tar -x -C "$work/src"
else
  upstream=$(<"$recipe/upstream")
  changelog=changelog.Debian.gz
  # Upstream build steps write into the tree, and the clone stays as it is.
  cp -a "$clone" "$work/src"
fi
SOURCE_DATE_EPOCH=$(git -C "$clone" show -s --format=%ct "$commit")
export SOURCE_DATE_EPOCH
maintainer=$(sed -n 's/^Maintainer: //p' "$recipe/control")

(
  cd "$work/src"
  # Not exported: upstream Makefiles read SRC and the like from the environment.
  # shellcheck disable=SC2034
  SRC=$work/src DEST=$dest PKG=$pkg RECIPE=$recipe UPSTREAM=$upstream COMMIT=$commit EXTRA=$extra
  # shellcheck source=scripts/lib.sh
  . "$root/scripts/lib.sh"
  # shellcheck source=/dev/null
  . "$recipe/install.sh"
)
# Upstream build steps can leave processes that write into the tree; as PID 1 of the
# build container, this shell kills them before the package is assembled.
if (($$ == 1)); then
  kill -KILL -1 2>/dev/null || true
fi

if [[ ! -f $doc/copyright ]]; then
  echo "build-deb.sh: $pkg has no copyright file" >&2
  exit 1
fi
if [[ -f $recipe/README.Debian && ! -e $doc/README.Debian ]]; then
  install -m644 "$recipe/README.Debian" "$doc/README.Debian"
fi
if [[ -f $recipe/lintian-overrides ]]; then
  install -Dm644 "$recipe/lintian-overrides" "$dest/usr/share/lintian/overrides/$pkg"
fi

{
  printf '%s (%s) unstable; urgency=medium\n\n' "$pkg" "$version"
  printf '  * Build of commit %s\n    of https://github.com/%s.\n' "$commit" "$upstream"
  if [[ ! -f $recipe/native ]]; then
    # resolve.sh reads this line to decide on a new revision.
    printf '  * Recipe of commit %s\n    of https://github.com/staticwire/zsh-users-deb.\n' "$recipe_commit"
  fi
  printf '\n -- %s  %s\n' "$maintainer" "$(date -u -R -d "@$SOURCE_DATE_EPOCH")"
} | gzip -9n >"$doc/$changelog"

assemble_deb "$dest" "$recipe/control" "$version" "$out/${pkg}_${version}_all.deb"
