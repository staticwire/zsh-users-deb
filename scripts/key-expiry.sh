#!/usr/bin/env bash
# Usage: key-expiry.sh <public key>
set -euo pipefail

public=$1
primary_days=30
start_days=60
switch_days=14

GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'gpgconf --kill all; rm -rf "$GNUPGHOME"' EXIT

now=$(date +%s)
never=$((now + 36500 * 86400))
listing=$(gpg --batch --quiet --show-keys --with-colons --fixed-list-mode "$public")
primary=$(awk -F: '$1 == "pub" { print $7; exit }' <<<"$listing")
mapfile -t subkeys < <(awk -F: '$1 == "sub" { s = ($12 ~ /s/ && $2 !~ /[rei]/); e = $7; next }
  $1 == "fpr" && s { print $10 " " e; s = 0 }' <<<"$listing")
if ((${#subkeys[@]} == 0)); then
  echo "key-expiry.sh: $public holds no usable signing subkey" >&2
  exit 1
fi

left() {
  echo "expires on $(date -u -d "@$1" +%F), in $((($1 - now) / 86400)) days"
}

failed=0
if [[ -z $primary ]]; then
  echo "The primary key in $public does not expire"
elif ((primary - now < primary_days * 86400)); then
  echo "key-expiry.sh: the primary key in $public $(left "$primary"); renew it" >&2
  failed=1
else
  echo "The primary key in $public $(left "$primary")"
fi

newest=0 oldest=$never oldest_fpr=''
for subkey in "${subkeys[@]}"; do
  read -r fpr expires <<<"$subkey"
  if [[ -z $expires ]]; then
    echo "Signing subkey $fpr in $public does not expire"
    expires=$never
  else
    echo "Signing subkey $fpr in $public $(left "$expires")"
  fi
  if ((expires > newest)); then
    newest=$expires
  fi
  if ((expires < oldest)); then
    oldest=$expires oldest_fpr=$fpr
  fi
done

if ((newest - now < start_days * 86400)); then
  echo "key-expiry.sh: the newest signing subkey in $public $(left "$newest"); add a new signing subkey" >&2
  failed=1
fi
if ((${#subkeys[@]} > 1 && oldest - now < switch_days * 86400)); then
  echo "key-expiry.sh: signing subkey $oldest_fpr in $public $(left "$oldest"); switch APT_SIGNING_KEY to a newer subkey and revoke this one" >&2
  failed=1
fi
exit "$failed"
