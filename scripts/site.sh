#!/usr/bin/env bash
# Usage: site.sh <url> <debs> <site> [--allow-empty] [--skipped <file>]
# Fills <site>/pool with the new .deb files in <debs> and the newest published versions, three per package.
set -euo pipefail
shopt -s nullglob

root=$(cd "$(dirname "$0")/.." && pwd)
url=$1 debs=$2 site=$3 allow_empty='' skipped=''
shift 3
while (($# > 0)); do
  case $1 in
    --allow-empty) allow_empty=$1 && shift ;;
    --skipped) skipped=$2 && shift 2 ;;
    *)
      echo "site.sh: unknown option $1" >&2
      exit 1
      ;;
  esac
done
keep=3
# shellcheck source=scripts/archive.sh
. "$root/scripts/archive.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$site/pool"
fetch_index "$url" "$work" "$allow_empty"
packages_tsv "$work/Packages" >"$work/index.tsv"
drop_withdrawn "$work/index.tsv" >"$work/published.tsv"
: >"$work/new.tsv"

# refuse <deb>
# Exits, or with --skipped records the package that <deb> names and succeeds.
refuse() {
  local file=${1##*/}
  if [[ -z $skipped ]]; then
    exit 1
  fi
  echo "site.sh: skipped $file" >&2
  echo "${file%%_*}" >>"$skipped"
}

for deb in "$debs"/*.deb; do
  if ! check_control "$deb"; then
    refuse "$deb"
    continue
  fi
  pkg=$(dpkg-deb --field "$deb" Package)
  version=$(dpkg-deb --field "$deb" Version)
  name=${pkg}_${version}_all.deb
  if [[ ${deb##*/} != "$name" || ! -d $root/packages/$pkg ]]; then
    echo "site.sh: $deb holds $pkg $version" >&2
    refuse "$deb"
    continue
  fi
  if ! check_files "$deb" "$pkg"; then
    refuse "$deb"
    continue
  fi
  if grep -q "^$pkg"$'\t' "$work/new.tsv"; then
    echo "site.sh: $debs holds more than one $pkg" >&2
    exit 1
  fi
  mapfile -t old < <(awk -F '\t' -v p="$pkg" '$1 == p { print $2 }' "$work/published.tsv")
  if ((${#old[@]} > 0)); then
    max=$(newest "${old[@]}")
    if ! dpkg --compare-versions "$version" gt "$max"; then
      echo "site.sh: $pkg $version does not sort above the published $max" >&2
      refuse "$deb"
      continue
    fi
  fi
  cp "$deb" "$site/pool/$name"
  printf '%s\t%s\n' "$pkg" "$version" >>"$work/new.tsv"
  echo "new  $pkg $version"
done

mapfile -t names < <(cut -f1 "$work/published.tsv" "$work/new.tsv" | LC_ALL=C sort -u)
for pkg in "${names[@]}"; do
  mapfile -t rest < <(awk -F '\t' -v p="$pkg" '$1 == p { print $2 }' "$work/published.tsv" "$work/new.tsv")
  for ((n = 0; n < keep && ${#rest[@]} > 0; n++)); do
    top=$(newest "${rest[@]}")
    others=()
    for v in "${rest[@]}"; do
      if [[ $v != "$top" ]]; then
        others+=("$v")
      fi
    done
    rest=("${others[@]}")
    entry=$(awk -F '\t' -v p="$pkg" -v v="$top" '$1 == p && $2 == v' "$work/published.tsv")
    if [[ -n $entry ]]; then
      IFS=$'\t' read -r _ _ file sum <<<"$entry"
      fetch_file "$url/$file" "$sum" "$site/$file"
      echo "keep $pkg $top"
    fi
  done
  for v in "${rest[@]}"; do
    echo "drop $pkg $v"
  done
done

gpg --batch --no-options --homedir "$(mktemp -d)" --dearmor \
  --output "$site/zsh-users-deb-archive-keyring.pgp" "$archive_key"
