#!/usr/bin/env bash
# Usage: conflicts.sh <outdir>, as root in debian:sid
# Writes vendor-completions.txt and zsh-completions.txt from Contents that apt verifies.
set -euo pipefail

out=$1
export DEBIAN_FRONTEND=noninteractive

apt-get update -qq
apt-get install -qq -y --no-install-recommends apt-file >/dev/null
# apt-file adds the Contents index targets, which the next update downloads.
apt-get update -qq

# shellcheck disable=SC2016 # apt expands the $(...) of the format
mapfile -t files < <(apt-get indextargets --format '$(IDENTIFIER) $(ARCHITECTURE) $(FILENAME)' |
  awk '$1 == "Contents-deb" { print $2 " " $3 }')
for arch in all amd64; do
  if ! printf '%s\n' "${files[@]}" | grep -q "^$arch "; then
    echo "conflicts.sh: no Contents-$arch from apt" >&2
    exit 1
  fi
done

printf '%s\n' "${files[@]}" | cut -d' ' -f2- | tr '\n' '\0' |
  xargs -0 /usr/lib/apt/apt-helper cat-file |
  awk -v vendor="$out/vendor-completions.txt" -v zsh="$out/zsh-completions.txt" '
    $1 ~ "^usr/share/zsh/vendor-completions/" {
      n = split($NF, owners, ",")
      list = ""
      for (i = 1; i <= n; i++) {
        sub(".*/", "", owners[i])
        list = list (i > 1 ? "," : "") owners[i]
      }
      print $1 "\t" list > vendor
    }
    $1 ~ "^usr/share/zsh/functions/Completion/[^/]+/_" && $NF ~ "/zsh-common$" {
      sub(".*/", "", $1)
      print $1 > zsh
    }
  '

for f in vendor-completions.txt zsh-completions.txt; do
  touch "$out/$f"
  LC_ALL=C sort -u -o "$out/$f" "$out/$f"
  echo "$f: $(wc -l <"$out/$f") lines"
done
chown "$(stat -c %u:%g "$out")" "$out/vendor-completions.txt" "$out/zsh-completions.txt"
