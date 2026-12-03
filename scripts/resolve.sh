#!/usr/bin/env bash
# Usage: resolve.sh <url> <outdir> [--conflicts <dir>], <dir> from conflicts.sh
# Writes <outdir>/packages.json with the packages to build and <outdir>/failed.json with the packages it could not resolve.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
url=$1 out=$2 conflicts=''
shift 2
while (($# > 0)); do
  case $1 in
    --conflicts) conflicts=$2 && shift 2 ;;
    *)
      echo "resolve.sh: unknown option $1" >&2
      exit 1
      ;;
  esac
done
# shellcheck source=scripts/archive.sh
. "$root/scripts/archive.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
fetch_index "$url" "$work"
packages_tsv "$work/Packages" >"$work/index.tsv"
drop_withdrawn "$work/index.tsv" >"$work/published.tsv"

# add <package> <version> <commit> <revision> <reason>
add() {
  if withdrawn "$1" "$2"; then
    echo "hold $1 $2: withdrawn"
    return 0
  fi
  echo "build $1 $2: $5"
  jq -cn --arg p "$1" --arg v "$2" --arg c "$3" --argjson r "$4" \
    '{package: $p, version: $v, commit: $c, revision: $r}' >>"$work/entries.jsonl"
}

# left_out_changed <clone> <deb>
# Succeeds when the zsh-completions files that Debian packages install differ from the ones <deb> leaves out.
left_out_changed() {
  git -C "$1" ls-tree --name-only HEAD src/ | sed -n 's|^src/\(_.*\)|\1|p' | LC_ALL=C sort >"$work/upstream.txt"
  dpkg-deb --fsys-tarfile "$2" | tar -t |
    sed -n 's|^\./usr/share/zsh/vendor-completions/\(_.*\)|\1|p' | LC_ALL=C sort >"$work/shipped.txt"
  cut -f1 "$conflicts/vendor-completions.txt" | sed 's|.*/||' | LC_ALL=C sort -u >"$work/debian.txt"
  ! LC_ALL=C comm -12 "$work/upstream.txt" "$work/debian.txt" |
    cmp -s - <(LC_ALL=C comm -23 "$work/upstream.txt" "$work/shipped.txt")
}

# resolve_one <package>
resolve_one() {
  local pkg=$1 recipe=$root/packages/$1
  if [[ -f $recipe/native ]]; then
    info=$("$root/scripts/package-version.sh" "$pkg" "$root")
    IFS=$'\t' read -r version _ _ <<<"$info"
    if awk -F '\t' -v p="$pkg" -v v="$version" '$1 == p && $2 == v { f = 1 } END { exit !f }' "$work/published.tsv"; then
      echo "keep $pkg $version"
    else
      add "$pkg" "$version" "" 1 "new commit"
    fi
    return 0
  fi

  clone=$work/src/$pkg
  clone --filter=blob:none --no-checkout "https://github.com/$(<"$recipe/upstream").git" "$clone"
  info=$("$root/scripts/package-version.sh" "$pkg" "$clone")
  IFS=$'\t' read -r version commit recipe_commit <<<"$info"
  upstream=${version%-1}

  mapfile -t same < <(awk -F '\t' -v p="$pkg" -v u="$upstream-" \
    '$1 == p && index($2, u) == 1 && substr($2, length(u) + 1) ~ /^[0-9]+$/ { print $2 }' "$work/published.tsv")
  if ((${#same[@]} == 0)); then
    add "$pkg" "$version" "$commit" 1 "new upstream commit"
    return 0
  fi
  latest=$(newest "${same[@]}")
  entry=$(awk -F '\t' -v p="$pkg" -v v="$latest" '$1 == p && $2 == v' "$work/published.tsv")
  IFS=$'\t' read -r _ _ file sum <<<"$entry"
  fetch_file "$url/$file" "$sum" "$work/$pkg.deb"
  published_recipe=$(dpkg-deb --fsys-tarfile "$work/$pkg.deb" | tar -xO "./usr/share/doc/$pkg/changelog.Debian.gz" |
    gzip -dc | sed -n -E 's/^  \* Recipe of commit ([0-9a-f]{40})$/\1/p')

  if [[ $published_recipe != "$recipe_commit" ]]; then
    reason="recipe of commit $recipe_commit"
  elif [[ $pkg == zsh-completions && -n $conflicts ]] && left_out_changed "$clone" "$work/$pkg.deb"; then
    reason="new list of files that Debian packages install"
  else
    echo "keep $pkg $latest"
    return 0
  fi
  revision=$((${latest##*-} + 1))
  info=$("$root/scripts/package-version.sh" "$pkg" "$clone" "$revision")
  IFS=$'\t' read -r version _ _ <<<"$info"
  add "$pkg" "$version" "$commit" "$revision" "$reason"
}

failed=()
: >"$work/entries.jsonl"
for recipe in "$root"/packages/*/; do
  pkg=$(basename "$recipe")
  set +e
  (
    set -e
    resolve_one "$pkg"
  )
  status=$?
  set -e
  if ((status != 0)); then
    echo "resolve.sh: $pkg failed with status $status" >&2
    failed+=("$pkg")
  fi
done

jq -cs . "$work/entries.jsonl" >"$out/packages.json"
jq -cn '$ARGS.positional' --args "${failed[@]}" >"$out/failed.json"
