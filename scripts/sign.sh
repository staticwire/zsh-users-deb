#!/usr/bin/env bash
# Usage: sign.sh <site>, with the secret signing subkey in APT_SIGNING_KEY
# Writes <site>/InRelease and checks it with the public key in keys/.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
site=$1
min_days=60
if [[ -z ${APT_SIGNING_KEY:-} ]]; then
  echo "sign.sh: APT_SIGNING_KEY is empty" >&2
  exit 1
fi

GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'gpgconf --kill all; rm -rf "$GNUPGHOME"' EXIT
gpg --batch --quiet --import <<<"$APT_SIGNING_KEY"
unset APT_SIGNING_KEY

# Subkeys that can sign and whose secret part is present, as fingerprint and expiry.
mapfile -t subkeys < <(gpg --batch --with-colons --fixed-list-mode --list-secret-keys |
  awk -F: '$1 == "ssb" { s = ($12 ~ /s/ && $15 == "+"); e = $7; next }
    $1 == "fpr" && s { print $10 "\t" e; s = 0 }')
if ((${#subkeys[@]} != 1)); then
  echo "sign.sh: APT_SIGNING_KEY holds ${#subkeys[@]} secret signing subkeys, not one" >&2
  exit 1
fi
IFS=$'\t' read -r fpr expires <<<"${subkeys[0]}"
if [[ -n $expires ]] && ((expires < $(date +%s) + min_days * 86400)); then
  echo "sign.sh: subkey $fpr expires on $(date -u -d "@$expires" +%F); renew it and update APT_SIGNING_KEY" >&2
  exit 1
fi

gpg --batch --yes --local-user "$fpr!" --digest-algo SHA512 --clearsign \
  --output "$site/InRelease" "$site/Release"

gpg --batch --no-options --homedir "$GNUPGHOME" --dearmor \
  --output "$GNUPGHOME/archive.gpg" "$root/keys/zsh-users-deb-archive-keyring.asc"
gpgv --keyring "$GNUPGHOME/archive.gpg" "$site/InRelease"
