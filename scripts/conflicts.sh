#!/usr/bin/env bash
# Usage: conflicts.sh <outdir>, as root in debian:sid
# Writes vendor-completions.txt and zsh-completions.txt from the Contents of bookworm, trixie, forky and sid that apt verifies.
set -euo pipefail

out=$1
releases=(bookworm trixie forky sid)
export DEBIAN_FRONTEND=noninteractive

printf 'Types: deb\nURIs: http://deb.debian.org/debian\nSuites: %s\nComponents: %s\nSigned-By: %s\n' \
  "${releases[*]}" 'main contrib non-free non-free-firmware' /usr/share/keyrings/debian-archive-keyring.gpg \
  >/etc/apt/sources.list.d/debian.sources
apt-get update -qq
apt-get install -qq -y --no-install-recommends apt-file >/dev/null
# apt-file adds the Contents index targets, which the next update downloads.
apt-get update -qq

# shellcheck disable=SC2016 # apt expands the $(...) of the format
mapfile -t files < <(apt-get indextargets --format '$(IDENTIFIER) $(RELEASE) $(ARCHITECTURE) $(FILENAME)' |
  awk '$1 == "Contents-deb" { print $2 " " $3 " " $4 }')
for release in "${releases[@]}"; do
  for arch in all amd64; do
    if ! printf '%s\n' "${files[@]}" | grep -q "^$release $arch "; then
      echo "conflicts.sh: no Contents-$arch of $release from apt" >&2
      exit 1
    fi
  done
done

printf '%s\n' "${files[@]}" | cut -d' ' -f3- | tr '\n' '\0' |
  xargs -0 /usr/lib/apt/apt-helper cat-file |
  awk -v vendor="$out/vendor-completions.txt" -v zsh="$out/zsh-completions.txt" '
    match($1, "^usr/share/zsh/vendor-completions/[^/]+") {
      path = substr($1, 1, RLENGTH)
      n = split($NF, owners, ",")
      for (i = 1; i <= n; i++) {
        sub(".*/", "", owners[i])
        if (owners[i] != "zsh-completions" && !((path, owners[i]) in seen)) {
          seen[path, owners[i]] = 1
          list[path] = list[path] (list[path] == "" ? "" : ",") owners[i]
        }
      }
    }
    $1 ~ "^usr/share/zsh/functions/Completion/[^/]+/_" && $NF ~ "/zsh-common$" {
      sub(".*/", "", $1)
      print $1 > zsh
    }
    END {
      for (path in list) {
        print path "\t" list[path] > vendor
      }
    }
  '

for f in vendor-completions.txt zsh-completions.txt; do
  touch "$out/$f"
  LC_ALL=C sort -u -o "$out/$f" "$out/$f"
  echo "$f: $(wc -l <"$out/$f") lines"
done
chown "$(stat -c %u:%g "$out")" "$out/vendor-completions.txt" "$out/zsh-completions.txt"
