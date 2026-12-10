#!/usr/bin/env bash
# Usage: check-site.sh <tar> <site>
# Unpacks the archive in <tar> into the new directory <site> and checks that Release covers Packages and Packages.gz, that by-hash/ holds both under their hashes and no file under another name, that Packages covers each file of pool/ and no version that withdrawn lists, and that the key file is the one in keys/.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tar=$1 site=$2
withdrawn=${WITHDRAWN:-$root/withdrawn}

fail() {
  echo "check-site.sh: $*" >&2
  exit 1
}

seconds() {
  local s
  s=$(date -u -d "$1" +%s) && [[ $(LC_ALL=C date -u -d "@$s" '+%a, %d %b %Y %H:%M:%S +0000') == "$1" ]] && echo "$s"
}

bad=$(tar -tvf "$tar" | awk 'NF != 6 || !(($1 ~ /^d/ && $6 ~ /^\.\/((pool|by-hash|by-hash\/SHA256|by-hash\/SHA512)\/)?$/) ||
  ($1 ~ /^-/ && $6 ~ /^\.\/(Packages|Packages\.gz|Release|zsh-users-deb-archive-keyring\.pgp|pool\/[A-Za-z0-9.+~_-]+\.deb)$/) ||
  ($1 ~ /^-/ && $6 ~ /^\.\/by-hash\/(SHA256\/[0-9a-f]{64}|SHA512\/[0-9a-f]{128})$/))')
if [[ -n $bad ]]; then
  fail "$tar holds ${bad//$'\n'/; }"
fi
mkdir "$site"
tar -xf "$tar" -C "$site"
for file in Release Packages Packages.gz zsh-users-deb-archive-keyring.pgp; do
  if [[ ! -f $site/$file ]]; then
    fail "$tar holds no $file"
  fi
done

home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
gpg --batch --no-options --homedir "$home" --dearmor --output "$home/key.pgp" "$root/keys/zsh-users-deb-archive-keyring.asc"
if ! cmp -s "$home/key.pgp" "$site/zsh-users-deb-archive-keyring.pgp"; then
  fail "zsh-users-deb-archive-keyring.pgp is not the key in keys/"
fi

conf=$(awk -F '"' '/^APT::FTPArchive::Release/ { r = 1; next } r && /^}/ { exit }
  r && NF == 3 { k = $1; gsub(/[ \t]/, "", k); print k "\t" $2 }' "$root/apt-ftparchive.conf")
valid=$(awk -F '\t' '$1 == "ValidTime" { print $2 }' <<<"$conf")
want=$({
  awk -F '\t' '$1 != "ValidTime" { print $1 ": " $2 }' <<<"$conf"
  printf '%s\n' Date Valid-Until SHA256: SHA512:
} | LC_ALL=C sort)
fields=$(awk '/^ / { next } /^(Date|Valid-Until):/ { print substr($0, 1, index($0, ":") - 1); next } { print }' \
  "$site/Release" | LC_ALL=C sort)
if [[ $fields != "$want" ]]; then
  fail "the fields of Release are not those that apt-ftparchive.conf sets"
fi
date=$(awk '/^Date:/ { print substr($0, 7) }' "$site/Release")
until=$(awk '/^Valid-Until:/ { print substr($0, 14) }' "$site/Release")
date_s=$(seconds "$date") || fail "Release has the Date $date"
until_s=$(seconds "$until") || fail "Release has the Valid-Until $until"
now=$(date +%s)
if ((date_s > now)); then
  fail "Release is dated $date, in the future"
fi
if ((date_s < now - 3600)); then
  fail "Release is dated $date, more than an hour ago"
fi
if ((until_s - date_s != valid)); then
  fail "Release is valid until $until, not $valid seconds after its Date"
fi

hashes=$(awk '/^[^ ]/ { s = $1; next } { $1 = $1; print s " " $0 }' "$site/Release" | LC_ALL=C sort)
want=$(for file in Packages Packages.gz; do
  size=$(stat -c %s "$site/$file")
  echo "SHA256: $(sha256sum <"$site/$file" | cut -d' ' -f1) $size $file"
  echo "SHA512: $(sha512sum <"$site/$file" | cut -d' ' -f1) $size $file"
done | LC_ALL=C sort)
if [[ $hashes != "$want" ]]; then
  fail "the hashes in Release are not those of Packages and Packages.gz"
fi
if ! gzip -dc "$site/Packages.gz" | cmp -s - "$site/Packages"; then
  fail "Packages.gz does not unpack to Packages"
fi
for type in SHA256 SHA512; do
  for file in Packages Packages.gz; do
    if ! cmp -s "$site/$file" "$site/by-hash/$type/$("${type,,}sum" <"$site/$file" | cut -d' ' -f1)"; then
      fail "by-hash/$type holds no copy of $file"
    fi
  done
  for file in "$site/by-hash/$type"/*; do
    if [[ $("${type,,}sum" <"$file" | cut -d' ' -f1) != "${file##*/}" ]]; then
      fail "by-hash/$type/${file##*/} is not named by its $type"
    fi
  done
done

entries=$(awk 'BEGIN { RS = ""; FS = "\n" }
  {
    p = v = f = z = a = b = ""
    np = nv = nf = nz = na = nb = 0
    for (i = 1; i <= NF; i++) {
      c = index($i, ":")
      if ($i ~ /^[ \t]/ || c == 0) continue
      k = tolower(substr($i, 1, c - 1))
      x = substr($i, c + 1)
      sub(/^[ \t]+/, "", x)
      if (k == "package") { p = x; np++ }
      else if (k == "version") { v = x; nv++ }
      else if (k == "filename") { f = x; nf++ }
      else if (k == "size") { z = x; nz++ }
      else if (k == "sha256") { a = x; na++ }
      else if (k == "sha512") { b = x; nb++ }
    }
    if (np != 1 || nv != 1 || nf != 1 || nz != 1 || na != 1 || nb != 1 ||
        p !~ /^[a-z0-9][a-z0-9.+-]+$/ || v !~ /^[0-9][A-Za-z0-9.+~-]*$/ || f != "pool/" p "_" v "_all.deb" ||
        z !~ /^[0-9]+$/ || a !~ /^[0-9a-f]{64}$/ || b !~ /^[0-9a-f]{128}$/) {
      print "check-site.sh: malformed entry " NR " in Packages" > "/dev/stderr"
      exit 1
    }
    print p "\t" f "\t" z "\t" a "\t" b
  }' "$site/Packages")
if [[ -z $entries ]]; then
  fail "Packages lists no package"
fi
listed=""
if [[ -f $withdrawn ]]; then
  listed=$(awk 'NF == 2 { print "pool/" $1 "_" $2 "_all.deb" }' "$withdrawn")
fi
while IFS=$'\t' read -r pkg file size sha256 sha512; do
  if [[ ! -d $root/packages/$pkg ]]; then
    fail "Packages lists $pkg, which has no recipe"
  fi
  if grep -qxF -- "$file" <<<"$listed"; then
    fail "Packages lists $file, which withdrawn names"
  fi
  if [[ ! -f $site/$file || $(stat -c %s "$site/$file") != "$size" ]] ||
    ! sha256sum --check --status <<<"$sha256  $site/$file" || ! sha512sum --check --status <<<"$sha512  $site/$file"; then
    fail "$file does not match its entry in Packages"
  fi
done <<<"$entries"
if ! diff <(cut -f2 <<<"$entries" | LC_ALL=C sort) <(cd "$site" && find pool -type f | LC_ALL=C sort) >&2; then
  fail "Packages does not list each file of pool/ once"
fi
echo "Release, Packages and the $(wc -l <<<"$entries") files of pool/ in $tar match"
