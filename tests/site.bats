#!/usr/bin/env bats

setup() {
  command -v dpkg-deb >/dev/null || skip "dpkg-deb is not installed"
  mkdir "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/debs"
  printf '%s\n' '#!/bin/sh' 'printf 404' >"$BATS_TEST_TMPDIR/bin/curl"
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  PATH=$BATS_TEST_TMPDIR/bin:$PATH
  # shellcheck source=scripts/archive.sh
  . scripts/archive.sh
}

# deb <package> <file>
deb() {
  local root=$BATS_TEST_TMPDIR/root-$1
  mkdir -p "$root/DEBIAN" "$root/${2%/*}"
  : >"$root/$2"
  (cd "$root" && md5sum "$2" >DEBIAN/md5sums)
  printf '%s\n' "Package: $1" 'Version: 1' 'Architecture: all' 'Maintainer: t <t@example.invalid>' 'Description: t' \
    >"$root/DEBIAN/control"
  dpkg-deb --root-owner-group --build "$root" "$BATS_TEST_TMPDIR/debs/$1_1_all.deb" >/dev/null
}

site() {
  run scripts/site.sh https://example.invalid "$BATS_TEST_TMPDIR/debs" "$BATS_TEST_TMPDIR/site" --allow-empty "$@"
}

@test "site.sh with --skipped records a refused package and publishes the others" {
  deb zsh-autosuggestions usr/share/zsh-autosuggestions/f
  deb zsh-completions usr/share/pam-configs/f
  site --skipped "$BATS_TEST_TMPDIR/skipped"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/site/pool/zsh-autosuggestions_1_all.deb" ]
  [ ! -e "$BATS_TEST_TMPDIR/site/pool/zsh-completions_1_all.deb" ]
  [ "$(cat "$BATS_TEST_TMPDIR/skipped")" = zsh-completions ]
}

@test "site.sh fails on a refused package without --skipped" {
  deb zsh-autosuggestions usr/share/zsh-autosuggestions/f
  deb zsh-completions usr/share/pam-configs/f
  site
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/pam-configs/f"* ]]
}

@test "check_deb accepts a package of a recipe, named after its fields" {
  deb zsh-antigen usr/share/zsh-antigen/f
  run check_deb "$BATS_TEST_TMPDIR/debs/zsh-antigen_1_all.deb"
  [ "$status" -eq 0 ]
}

@test "check_deb refuses a package without a recipe" {
  deb zsh-foo usr/share/zsh-foo/f
  run check_deb "$BATS_TEST_TMPDIR/debs/zsh-foo_1_all.deb"
  [ "$status" -eq 1 ]
  [[ $output == *"holds zsh-foo 1"* ]]
}

@test "check_deb refuses a file name that differs from the fields" {
  deb zsh-antigen usr/share/zsh-antigen/f
  mv "$BATS_TEST_TMPDIR/debs/zsh-antigen_1_all.deb" "$BATS_TEST_TMPDIR/debs/zsh-antigen_2_all.deb"
  run check_deb "$BATS_TEST_TMPDIR/debs/zsh-antigen_2_all.deb"
  [ "$status" -eq 1 ]
  [[ $output == *"holds zsh-antigen 1"* ]]
}
