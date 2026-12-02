#!/usr/bin/env bats

setup() {
  # shellcheck source=scripts/archive.sh
  . scripts/archive.sh
  mkdir "$BATS_TEST_TMPDIR/bin"
  PATH=$BATS_TEST_TMPDIR/bin:$PATH
  printf '#!/bin/sh\n' >"$BATS_TEST_TMPDIR/bin/sleep"
  chmod +x "$BATS_TEST_TMPDIR/bin/sleep"
  root=$BATS_TEST_TMPDIR/root
}

fake_git() {
  printf '%s\n' '#!/usr/bin/env bash' \
    "n=\$(cat '$BATS_TEST_TMPDIR/calls' 2>/dev/null || echo 0)" \
    "echo \$((n + 1)) >'$BATS_TEST_TMPDIR/calls'" \
    "((n + 1 >= $1))" >"$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
}

stage() {
  command -v dpkg-deb >/dev/null || skip "dpkg-deb is not installed"
  mkdir -p "$root/DEBIAN" "$root/usr/share/t"
  printf '%s\n' 'Package: t' 'Version: 1' 'Architecture: all' 'Maintainer: t <t@example.invalid>' 'Description: t' \
    >"$root/DEBIAN/control"
}

check_built() {
  dpkg-deb --root-owner-group --build "$root" "$BATS_TEST_TMPDIR/t.deb" >/dev/null
  run check_files "$BATS_TEST_TMPDIR/t.deb"
}

@test "check_files accepts files under /usr/share" {
  stage
  : >"$root/usr/share/t/f"
  check_built
  [ "$status" -eq 0 ]
}

@test "check_files refuses a file outside /usr/share" {
  stage
  mkdir -p "$root/etc/profile.d"
  : >"$root/etc/profile.d/t.sh"
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./etc/profile.d/t.sh"* ]]
}

@test "check_files refuses a symlink under /usr/share" {
  stage
  ln -s /etc "$root/usr/share/t/etc"
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/t/etc -> /etc"* ]]
}

@test "check_files refuses a setuid file" {
  stage
  : >"$root/usr/share/t/f"
  chmod 4755 "$root/usr/share/t/f"
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/t/f"* ]]
}

@test "check_files refuses a group-writable file" {
  stage
  : >"$root/usr/share/t/f"
  chmod 664 "$root/usr/share/t/f"
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/t/f"* ]]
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
