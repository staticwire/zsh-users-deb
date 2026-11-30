#!/usr/bin/env bash
# Usage: test-install.sh <dir>, as root in debian:trixie or debian:sid
# Upgrades Debian's packages and an OBS stand-in to the .deb files in <dir>, then loads them.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
debs=$(realpath "$1")
export DEBIAN_FRONTEND=noninteractive
work=$(mktemp -d)
ours=(zsh-completions zsh-autosuggestions zsh-syntax-highlighting zsh-history-substring-search zsh-antigen
  zsh-users-deb-archive-keyring)
keyring=/usr/share/keyrings/zsh-users-deb-archive-keyring.pgp

step() { printf '\n== %s\n' "$*"; }
fail() {
  echo "test-install.sh: $*" >&2
  exit 1
}
show() { dpkg-query -W -f '${Package} ${Version} ${Architecture}\n' "$@"; }

. /etc/os-release
step "$PRETTY_NAME: Debian packages of the same names"
apt-get update -qq
apt-get install -qq -y --no-install-recommends zsh zsh-autosuggestions zsh-syntax-highlighting zsh-antigen >/dev/null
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

step "Upgrade to $1"
apt-get install -qq -y --no-install-recommends "$debs"/*.deb >/dev/null
show "${ours[@]}"
for deb in "$debs"/*.deb; do
  pkg=$(dpkg-deb -f "$deb" Package)
  if [[ $(dpkg-query -W -f '${Version}' "$pkg") != "$(dpkg-deb -f "$deb" Version)" ]]; then
    fail "$pkg is not at the version of $deb"
  fi
done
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
