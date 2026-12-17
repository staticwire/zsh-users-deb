#!/usr/bin/env bash
# Usage: listing.sh <site> [<times>], <times> as attestations.sh --times writes it
# Writes index.html into every directory of <site>, a table of its subdirectories and files.
set -euo pipefail

site=${1%/} times=${2:-}
declare -A built=()
if [[ -n $times ]]; then
  while IFS=$'\t' read -r name epoch; do
    built[$name]=$epoch
  done <"$times"
fi
stamp=$(sed -n 's/^Date: //p' "$site/Release")
if [[ -z $stamp ]]; then
  echo "listing.sh: $site/Release has no Date" >&2
  exit 1
fi
indexed=$(date -u -d "$stamp" '+%F %H:%M')

page_head() {
  cat <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<meta name="color-scheme" content="dark">
<title>Index of /zsh-users-deb/$1</title>
<style>
body { margin: 0; padding: 24px; background: #1e1e1e; color: #d4d4d4; font: 14px/1.6 ui-monospace, "DejaVu Sans Mono", Menlo, Consolas, monospace; }
h1 { margin: 0 0 16px; padding-bottom: 12px; border-bottom: 1px solid #404040; font-size: 20px; font-weight: normal; }
a { color: #4fc3f7; text-decoration: none; }
a:hover { color: #81d4fa; text-decoration: underline; }
table { width: 100%; border-collapse: collapse; }
th, td { padding: 6px 12px; text-align: left; }
th { background: #252526; border-bottom: 2px solid #404040; color: #9e9e9e; font-weight: normal; }
td:first-child { word-break: break-all; }
th + th, td + td { text-align: right; white-space: nowrap; }
tr:hover td { background: #2d2d2d; }
</style>
</head>
<body>
<h1>Index of /zsh-users-deb/$1</h1>
<table>
<tr><th>Name</th><th>Modified (UTC)</th><th>Size</th></tr>
EOF
}

modified() {
  if [[ $1 != *.deb ]]; then
    echo "$indexed"
    return
  fi
  if [[ -n $times ]]; then
    local name=${1##*/}
    if [[ ! ${built[$name]:-} =~ ^[0-9]+$ ]]; then
      echo "listing.sh: $times has no build time for $name" >&2
      exit 1
    fi
    date -u -d "@${built[$name]}" '+%F %H:%M'
    return
  fi
  local head=''
  IFS= read -r -N 36 head <"$1" || true
  if [[ ${head:0:8} != $'!<arch>\n' || ! ${head:24:12} =~ ^([0-9]+)\ *$ ]]; then
    echo "listing.sh: cannot read the date of $1" >&2
    exit 1
  fi
  date -u -d "@${BASH_REMATCH[1]}" '+%F %H:%M'
}

row() {
  if [[ ! $1 =~ ^[A-Za-z0-9.+~_-]+$ ]]; then
    echo "listing.sh: refusing the name $1" >&2
    exit 1
  fi
  local date=-
  if [[ -n $3 ]]; then
    date=$(modified "$3")
  fi
  printf '<tr><td><a href="%s%s">%s%s</a></td><td>%s</td><td>%s</td></tr>\n' "$1" "$2" "$1" "$2" "$date" "$4"
}

while IFS= read -r -d '' dir; do
  path=${dir#"$site"}
  path=${path#/}
  path=${path:+$path/}
  {
    page_head "$path"
    if [[ -n $path ]]; then
      row .. / '' -
    fi
    find "$dir" -mindepth 1 -maxdepth 1 -type d -printf '%f\0' | LC_ALL=C sort -z |
      while IFS= read -r -d '' name; do
        row "$name" / '' -
      done
    find "$dir" -mindepth 1 -maxdepth 1 -type f ! -name index.html -printf '%s/%f\0' | LC_ALL=C sort -z -t/ -k2 |
      while IFS= read -r -d '' entry; do
        row "${entry#*/}" '' "$dir/${entry#*/}" "$(LC_ALL=C numfmt --to=iec "${entry%%/*}")"
      done
    printf '</table>\n</body>\n</html>\n'
  } >"$dir/index.html"
done < <(find "$site" -type d -print0)
