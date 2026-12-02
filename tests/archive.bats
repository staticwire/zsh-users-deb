#!/usr/bin/env bats

setup() {
  # shellcheck source=scripts/archive.sh
  . scripts/archive.sh
  mkdir "$BATS_TEST_TMPDIR/bin"
  PATH=$BATS_TEST_TMPDIR/bin:$PATH
  printf '#!/bin/sh\n' >"$BATS_TEST_TMPDIR/bin/sleep"
  chmod +x "$BATS_TEST_TMPDIR/bin/sleep"
}

fake_git() {
  printf '%s\n' '#!/usr/bin/env bash' \
    "n=\$(cat '$BATS_TEST_TMPDIR/calls' 2>/dev/null || echo 0)" \
    "echo \$((n + 1)) >'$BATS_TEST_TMPDIR/calls'" \
    "((n + 1 >= $1))" >"$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
}

build_deb() {
  command -v dpkg-deb >/dev/null || skip "dpkg-deb is not installed"
  local root=$BATS_TEST_TMPDIR/root
  mkdir -p "$root/DEBIAN" "$root/${1%/*}"
  : >"$root/$1"
  printf '%s\n' 'Package: t' 'Version: 1' 'Architecture: all' 'Maintainer: t <t@example.invalid>' 'Description: t' \
    >"$root/DEBIAN/control"
  dpkg-deb --root-owner-group --build "$root" "$BATS_TEST_TMPDIR/t.deb" >/dev/null
}

@test "check_paths accepts files under /usr/share" {
  build_deb usr/share/zsh/vendor-completions/_t
  run check_paths "$BATS_TEST_TMPDIR/t.deb"
  [ "$status" -eq 0 ]
}

@test "check_paths refuses a file outside /usr/share" {
  build_deb etc/profile.d/t.sh
  run check_paths "$BATS_TEST_TMPDIR/t.deb"
  [ "$status" -eq 1 ]
  [[ $output == *"./etc/profile.d/t.sh"* ]]
}

@test "clone tries again after a failed git clone" {
  fake_git 3
  run clone https://example.invalid/repo.git "$BATS_TEST_TMPDIR/repo"
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" -eq 3 ]
}

@test "clone gives up after three failures" {
  fake_git 4
  run clone https://example.invalid/repo.git "$BATS_TEST_TMPDIR/repo"
  [ "$status" -eq 1 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" -eq 3 ]
  [[ $output == *"failed three times"* ]]
}
