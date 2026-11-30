#!/usr/bin/env bash
# Usage: test-install.sh <dir> | --uri <uri>, as root in debian:bookworm, debian:trixie, debian:forky or debian:sid
# Upgrades Debian's packages and an OBS stand-in to ours, from .deb files or from the signed archive at <uri>.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
uri=
if [[ $1 == --uri ]]; then
  uri=${2%/}/
else
  debs=$(realpath "$1")
fi
export DEBIAN_FRONTEND=noninteractive
work=$(mktemp -d)
ours=(zsh-completions zsh-autosuggestions zsh-syntax-highlighting zsh-history-substring-search zsh-antigen
  zsh-users-deb-archive-keyring)
keyring=/usr/share/keyrings/zsh-users-deb-archive-keyring.pgp
sources=/etc/apt/sources.list.d/zsh-users-deb.sources

step() { printf '\n== %s\n' "$*"; }
fail() {
  echo "test-install.sh: $*" >&2
  exit 1
}
show() { dpkg-query -W -f '${Package} ${Version} ${Architecture}\n' "$@"; }
# add_sources <keyring>
add_sources() {
  printf 'Types: deb\nURIs: %s\nSuites: /\nSigned-By: %s\n' "$uri" "$1" >"$sources"
}

# shellcheck source=/dev/null
. /etc/os-release
step "$PRETTY_NAME: Debian packages of the same names"
apt-get update -qq
apt-get install -qq -y --no-install-recommends ca-certificates zsh zsh-autosuggestions zsh-syntax-highlighting \
  zsh-antigen >/dev/null
show zsh zsh-autosuggestions zsh-syntax-highlighting zsh-antigen

step "Stand-in for the OBS zsh-completions"
mkdir -p "$work/obs/DEBIAN" "$work/obs/usr/share/zsh/site-functions"
cat >"$work/obs/DEBIAN/control" <<EOF
Package: zsh-completions
Version: 0.34.0-1+2.567
Architecture: $(dpkg --print-architecture)
Maintainer: test <test@example.invalid>
Depends: zsh
Description: stand-in for the OBS package
EOF
: >"$work/obs/usr/share/zsh/site-functions/_afew"
dpkg-deb --root-owner-group --build "$work/obs" "$work/obs.deb" >/dev/null
dpkg -i "$work/obs.deb" >/dev/null
show zsh-completions

if [[ -n $uri ]]; then
  step "Upgrade from $uri"
  # apt checks InRelease with the key of this repository, and the packages by their hashes in it.
  add_sources "$root/keys/zsh-users-deb-archive-keyring.asc"
  apt-get update -qq
  apt-get install -qq -y --no-install-recommends "${ours[@]}" >/dev/null
  show "${ours[@]}"
  # shellcheck disable=SC2016 # apt expands the $(...) of the format
  mapfile -t lists < <(apt-get indextargets --format '$(IDENTIFIER) $(REPO_URI) $(FILENAME)' |
    awk -v u="${uri%/}" '{ sub("/+$", "", $2) } $1 == "Packages" && $2 == u { print $3 }')
  if ((${#lists[@]} != 1)); then
    fail "apt lists ${#lists[@]} Packages files of $uri"
  fi
  /usr/lib/apt/apt-helper cat-file "${lists[0]}" >"$work/Packages"
  for pkg in "${ours[@]}"; do
    mapfile -t versions < <(awk -v p="$pkg" 'BEGIN { RS = ""; FS = "\n" }
      { v = ""; m = 0; for (i = 1; i <= NF; i++) { if ($i == "Package: " p) m = 1; if ($i ~ /^Version: /) v = substr($i, 10) } }
      m { print v }' "$work/Packages")
    newest=${versions[0]:-}
    for v in "${versions[@]}"; do
      if dpkg --compare-versions "$v" gt "$newest"; then
        newest=$v
      fi
    done
    if [[ $(dpkg-query -W -f '${Version}' "$pkg") != "$newest" ]]; then
      fail "$pkg is not at $newest, the newest version at $uri"
    fi
  done
  # apt downloads as _apt
  chmod 755 "$work"
  install -d -o _apt "$work/apt"
  /usr/lib/apt/apt-helper download-file "${uri}zsh-users-deb-archive-keyring.pgp" "$work/apt/key.pgp" >/dev/null
  if ! cmp "$work/apt/key.pgp" "$keyring"; then
    fail "the key at $uri differs from the one in $keyring"
  fi
  step "apt update with the key of zsh-users-deb-archive-keyring"
  add_sources "$keyring"
  apt-get update -qq
else
  step "Upgrade to $1"
  apt-get install -qq -y --no-install-recommends "$debs"/*.deb >/dev/null
  show "${ours[@]}"
  for deb in "$debs"/*.deb; do
    pkg=$(dpkg-deb -f "$deb" Package)
    if [[ $(dpkg-query -W -f '${Version}' "$pkg") != "$(dpkg-deb -f "$deb" Version)" ]]; then
      fail "$pkg is not at the version of $deb"
    fi
  done
fi
if [[ -e /usr/share/zsh/site-functions/_afew ]]; then
  fail "the file of the OBS package is still there"
fi
if [[ ! -s $keyring ]]; then
  fail "$keyring is missing"
fi

step "Load in zsh"
useradd --create-home tester
runuser -u tester -- zsh -f "$root/tests/load.zsh"

step "Purge"
apt-get purge -qq -y "${ours[@]}" >/dev/null
for path in /usr/share/zsh-autosuggestions /usr/share/zsh-syntax-highlighting \
  /usr/share/zsh-history-substring-search /usr/share/zsh-antigen "$keyring"; do
  if [[ -e $path ]]; then
    fail "$path is still there after purge"
  fi
done
echo ok
