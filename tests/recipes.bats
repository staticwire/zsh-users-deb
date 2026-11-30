#!/usr/bin/env bats

packages() {
  find packages -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort
}

@test "every recipe has control, install.sh and an upstream or native file" {
  for p in $(packages); do
    [ -f "packages/$p/control" ]
    [ -f "packages/$p/install.sh" ]
    if [ -f "packages/$p/native" ]; then
      [ ! -e "packages/$p/upstream" ]
      read -ra paths <"packages/$p/native"
      for path in "${paths[@]}"; do
        [ -e "$path" ]
      done
    else
      grep -qxE 'zsh-users/[a-z-]+' "packages/$p/upstream"
    fi
  done
}

@test "control files carry the fields build-deb.sh expects" {
  for p in $(packages); do
    c=packages/$p/control
    grep -qx "Package: $p" "$c"
    grep -qx 'Architecture: all' "$c"
    grep -qx 'Maintainer: staticwire <staticwire@riseup.net>' "$c"
    ! grep -qE '^(Version|Installed-Size):' "$c"
  done
}

@test "control lines fit 80 columns" {
  for p in $(packages); do
    ! grep -nE '^.{81,}' "packages/$p/control"
  done
}

@test "README.Debian prose wraps at 72 columns" {
  for f in packages/*/README.Debian; do
    ! grep -nvE '^    ' "$f" | grep -E '^[0-9]+:.{73,}'
  done
}
