#!/usr/bin/env bats

packages() {
  find packages -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort
}

@test "every recipe has upstream, control and install.sh" {
  for p in $(packages); do
    [ -f "packages/$p/upstream" ]
    [ -f "packages/$p/control" ]
    [ -f "packages/$p/install.sh" ]
    grep -qxE 'zsh-users/[a-z-]+' "packages/$p/upstream"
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
