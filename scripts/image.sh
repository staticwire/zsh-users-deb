#!/usr/bin/env bash
# Usage: image.sh <dockerfile> [<stage>]
# Prints the image of the first FROM line, or of FROM ... AS <stage>, and fails unless a digest pins it.
set -euo pipefail

file=$1 stage=${2:-}
if [[ -n $stage ]]; then
  ref=$(awk -v s="$stage" 'NF == 4 && $1 == "FROM" && $3 == "AS" && $4 == s { print $2 }' "$file")
else
  ref=$(awk '$1 == "FROM" { print $2; exit }' "$file")
fi
if [[ ! $ref =~ ^[a-z0-9]+([._/-][a-z0-9]+)*:[A-Za-z0-9._-]+@sha256:[0-9a-f]{64}$ ]]; then
  echo "image.sh: $file must pin ${stage:-its image} as FROM <image>:<tag>@sha256:<digest>, not '$ref'" >&2
  exit 1
fi
echo "$ref"
