#!/usr/bin/env bash
# Usage: key-expiry.sh <public key>
set -euo pipefail

public=$1
min_days=60

GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'gpgconf --kill all; rm -rf "$GNUPGHOME"' EXIT

latest=$(gpg --batch --quiet --show-keys --with-colons --fixed-list-mode "$public" |
  awk -F: '$1 == "sub" && $12 ~ /s/ && $2 !~ /[rei]/ { if ($7 == "") never = 1; else if ($7 > best) best = $7 }
    END { print (never ? "never" : best + 0) }')
if [[ $latest == never ]]; then
  echo "The signing subkey in $public does not expire"
  exit 0
fi
if ((latest == 0)); then
  echo "key-expiry.sh: $public holds no usable signing subkey" >&2
  exit 1
fi
days=$(((latest - $(date +%s)) / 86400))
if ((days < min_days)); then
  echo "key-expiry.sh: the signing subkey in $public expires on $(date -u -d "@$latest" +%F), in $days days; renew it and update $public and APT_SIGNING_KEY" >&2
  exit 1
fi
echo "The signing subkey in $public expires on $(date -u -d "@$latest" +%F), in $days days"
