#!/usr/bin/env bash
# Usage: build-deb.sh <package> <clone> <outdir> [<extra>]
# Builds the .deb of the commit in <clone>; build.sh runs it in the build image.
set -euo pipefail
umask 022

root=$(cd "$(dirname "$0")/.." && pwd)
pkg=$1 clone=$2 out=$3 extra=${4:-}
recipe=$root/packages/$pkg
if [[ ! -f $recipe/control || ! -f $recipe/install.sh || ! -f $recipe/upstream ]]; then
  echo "build-deb.sh: no recipe for $pkg" >&2
  exit 1
fi

upstream=$(<"$recipe/upstream")
maintainer=$(sed -n 's/^Maintainer: //p' "$recipe/control")
version=$("$root/scripts/version.sh" "$clone")
commit=$(git -C "$clone" rev-parse HEAD)
SOURCE_DATE_EPOCH=$(git -C "$clone" show -s --format=%ct HEAD)
export SOURCE_DATE_EPOCH

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Upstream build steps write into the tree, and the clone stays as it is.
cp -a "$clone" "$work/src"
dest=$work/root
doc=$dest/usr/share/doc/$pkg
mkdir -p "$dest/DEBIAN"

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
  printf '  * Build of commit %s\n    of https://github.com/%s.\n\n' "$commit" "$upstream"
  printf ' -- %s  %s\n' "$maintainer" "$(date -u -R -d "@$SOURCE_DATE_EPOCH")"
} | gzip -9n >"$doc/changelog.Debian.gz"

# Debian Policy 12.3 and 12.7: changelogs always, other docs over 4 KiB.
find "$doc" -type f ! -name copyright ! -name README.Debian ! -name '*.gz' -print0 |
  while IFS= read -r -d '' f; do
    case ${f##*/} in
      changelog* | NEWS*) gzip -9n "$f" ;;
      *) if (($(stat -c %s "$f") > 4096)); then gzip -9n "$f"; fi ;;
    esac
  done

find "$dest" -type d -exec chmod 0755 {} +
find "$dest" -type f -exec chmod 0644 {} +

(cd "$dest" && find . -path ./DEBIAN -prune -o -type f -printf '%P\0' |
  LC_ALL=C sort -z | xargs -0 -r md5sum) >"$dest/DEBIAN/md5sums"

# The rule of dpkg-gencontrol: files and symlinks in KiB rounded up, 1 for
# anything else.
size=$(cd "$dest" && find . -path ./DEBIAN -prune -o ! -path . -printf '%y %s\n' |
  awk '{ if ($1 == "f" || $1 == "l") s += int(($2 + 1023) / 1024); else s += 1 } END { print s }')

awk -v v="$version" -v s="$size" '
  { print }
  /^Package:/ { print "Version: " v }
  /^Maintainer:/ { print "Installed-Size: " s }
' "$recipe/control" >"$dest/DEBIAN/control"
chmod 0644 "$dest/DEBIAN/control" "$dest/DEBIAN/md5sums"

find "$dest" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +

deb=$out/${pkg}_${version}_all.deb
dpkg-deb --root-owner-group -Zxz --build "$dest" "$deb" >/dev/null
echo "$deb"
