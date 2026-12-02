#!/usr/bin/env bash
# Usage: sign.sh <site>, with the secret signing subkey in APT_SIGNING_KEY
# Writes <site>/InRelease and checks it with the public key in keys/.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
site=$1
public=${ARCHIVE_KEY:-$root/keys/zsh-users-deb-archive-keyring.asc}
if [[ -z ${APT_SIGNING_KEY:-} ]]; then
  echo "sign.sh: APT_SIGNING_KEY is empty" >&2
  exit 1
fi

day() {
  if [[ -n $1 ]]; then date -u -d "@$1" +%F; else echo never; fi
}

GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'gpgconf --kill all; rm -rf "$GNUPGHOME"' EXIT
gpg --batch --quiet --import <<<"$APT_SIGNING_KEY"
unset APT_SIGNING_KEY

if gpg --batch --with-colons --fixed-list-mode --list-secret-keys |
  awk -F: '$1 == "sec" && $15 != "#" { found = 1 } END { exit !found }'; then
  echo "sign.sh: APT_SIGNING_KEY holds the secret primary key; export only the signing subkey" >&2
  exit 1
fi

# Subkeys that can sign and whose secret part is present, as fingerprint and expiry.
mapfile -t subkeys < <(gpg --batch --with-colons --fixed-list-mode --list-secret-keys |
  awk -F: '$1 == "ssb" { s = ($12 ~ /s/ && $15 == "+"); e = $7; next }
    $1 == "fpr" && s { print $10 "\t" e; s = 0 }')
if ((${#subkeys[@]} != 1)); then
  echo "sign.sh: APT_SIGNING_KEY holds ${#subkeys[@]} secret signing subkeys, not one" >&2
  exit 1
fi
IFS=$'\t' read -r fpr expires <<<"${subkeys[0]}"

if ! listed=$(gpg --batch --quiet --show-keys --with-colons --fixed-list-mode "$public" |
  awk -F: -v fpr="$fpr" '$1 == "sub" { v = $2; c = $12; e = $7; next }
    $1 == "fpr" && $10 == fpr { found = 1; print (v ~ /[rei]/ || c !~ /s/ ? "unusable" : "usable") "\t" e }
    END { exit !found }'); then
  echo "sign.sh: $public does not hold subkey $fpr" >&2
  exit 1
fi
IFS=$'\t' read -r state public_expires <<<"$listed"
if [[ $state != usable ]]; then
  echo "sign.sh: subkey $fpr is revoked, expired or cannot sign in $public" >&2
  exit 1
fi
if [[ $public_expires != "$expires" ]]; then
  echo "sign.sh: subkey $fpr expires $(day "$expires") in APT_SIGNING_KEY and $(day "$public_expires") in $public; update both" >&2
  exit 1
fi

gpg --batch --yes --local-user "$fpr!" --digest-algo SHA512 --clearsign \
  --output "$site/InRelease" "$site/Release"

gpg --batch --no-options --homedir "$GNUPGHOME" --dearmor \
  --output "$GNUPGHOME/archive.gpg" "$public"
if ! status=$(gpgv --status-fd 1 --keyring "$GNUPGHOME/archive.gpg" "$site/InRelease" 2>/dev/null) ||
  ! grep -q "^\[GNUPG:\] VALIDSIG $fpr " <<<"$status" ||
  grep -qE '^\[GNUPG:\] (EXPKEYSIG|REVKEYSIG|EXPSIG|BADSIG|ERRSIG) ' <<<"$status"; then
  echo "sign.sh: $site/InRelease is not a good signature of $fpr under $public" >&2
  printf '%s\n' "$status" >&2
  exit 1
fi
