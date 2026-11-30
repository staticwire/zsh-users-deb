# shellcheck shell=bash
# Helpers for packages/*/install.sh. build-deb.sh sources this file and sets
# SRC, DEST, PKG, RECIPE, UPSTREAM, COMMIT and EXTRA.

doc_dir() {
  printf '%s/usr/share/doc/%s\n' "$DEST" "$PKG"
}

# install_doc <file> [<name>]
install_doc() {
  install -Dm644 "$1" "$(doc_dir)/${2:-$(basename "$1")}"
}

# check_license <file> <sha256>
check_license() {
  local sum
  sum=$(sha256sum "$1" | cut -d' ' -f1)
  if [[ $sum != "$2" ]]; then
    echo "$PKG: $1 changed upstream (sha256 $sum), review it and update the recipe" >&2
    return 1
  fi
}

# header_comment <file>
# Prints the comment between the first two lines of 20 or more '#', unprefixed.
header_comment() {
  awk '
    /^#+$/ && length($0) >= 20 { n++; next }
    n == 1 { sub(/^# ?/, ""); line[++c] = $0 }
    n == 2 { exit }
    END {
      first = 1; while (first <= c && line[first] == "") first++
      last = c; while (last >= first && line[last] == "") last--
      for (i = first; i <= last; i++) print line[i]
    }
  ' "$1"
}

# copyright_lines <file>
# Prints the holders named on the Copyright lines of <file>.
copyright_lines() {
  sed -n -E 's/^[#[:space:]]*copyright[[:space:]]+(\(c\)|\xc2\xa9)[[:space:]]*//Ip' "$1"
}

# copyright_dep5 <license> <holders> <license-file> [<comment>]
# Writes copyright in copyright-format 1.0, with <license-file> verbatim.
copyright_dep5() {
  local license=$1 holders=$2 file=$3 comment=${4:-}
  install -d "$(doc_dir)"
  {
    echo 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/'
    echo "Upstream-Name: ${UPSTREAM#*/}"
    echo "Upstream-Contact: https://github.com/$UPSTREAM/issues"
    echo "Source: https://github.com/$UPSTREAM"
    if [[ $UPSTREAM == staticwire/zsh-users-deb ]]; then
      echo "Comment: Built from commit $COMMIT"
    else
      echo "Comment: Unofficial build of commit $COMMIT"
      echo " from https://github.com/staticwire/zsh-users-deb"
    fi
    if [[ -n $comment ]]; then
      echo ' .'
      printf '%s\n' "$comment" | fold -s -w 72 | sed -e 's/[[:space:]]*$//' -e 's/^/ /'
    fi
    echo
    echo 'Files: *'
    printf '%s\n' "$holders" | sed '/^[[:space:]]*$/d' | awk 'NR == 1 { print "Copyright: " $0; next } { print " " $0 }'
    echo "License: $license"
    sed -e 's/[[:space:]]*$//' -e 's/^$/./' -e 's/^/ /' "$file"
  } >"$(doc_dir)/copyright"
}
