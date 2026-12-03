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
  run check_files "$BATS_TEST_TMPDIR/t.deb" "${1:-t}"
}

tar_built() {
  printf '2.0\n' >"$BATS_TEST_TMPDIR/debian-binary"
  tar -C "$root/DEBIAN" -cf "$BATS_TEST_TMPDIR/control.tar" .
  tar -C "$root" -cf "$BATS_TEST_TMPDIR/data.tar" --exclude ./DEBIAN "$@" .
  {
    printf '!<arch>\n'
    for member in debian-binary control.tar data.tar; do
      printf '%-16s%-12s%-6s%-6s%-8s%-10s`\n' "$member" 0 0 0 100644 "$(stat -c %s "$BATS_TEST_TMPDIR/$member")"
      cat "$BATS_TEST_TMPDIR/$member"
    done
  } >"$BATS_TEST_TMPDIR/t.deb"
  run check_files "$BATS_TEST_TMPDIR/t.deb" t
}

@test "check_files accepts the directories of its package" {
  stage
  mkdir -p "$root/usr/share/doc/t" "$root/usr/share/lintian/overrides"
  : >"$root/usr/share/t/f"
  : >"$root/usr/share/doc/t/copyright"
  : >"$root/usr/share/lintian/overrides/t"
  check_built
  [ "$status" -eq 0 ]
}

@test "check_files refuses another directory under /usr/share" {
  stage
  mkdir -p "$root/usr/share/pam-configs"
  : >"$root/usr/share/pam-configs/t"
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/pam-configs/t"* ]]
}

@test "check_files refuses the directory of another package" {
  stage
  mkdir -p "$root/usr/share/u"
  : >"$root/usr/share/u/f"
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/u/f"* ]]
}

@test "check_files accepts vendor completions of zsh-completions alone" {
  stage
  rmdir "$root/usr/share/t"
  mkdir -p "$root/usr/share/zsh/vendor-completions"
  : >"$root/usr/share/zsh/vendor-completions/_t"
  check_built zsh-completions
  [ "$status" -eq 0 ]
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/zsh/vendor-completions/_t"* ]]
}

@test "check_files refuses a directory in vendor completions" {
  stage
  rmdir "$root/usr/share/t"
  mkdir -p "$root/usr/share/zsh/vendor-completions/_t"
  : >"$root/usr/share/zsh/vendor-completions/_t/f"
  check_built zsh-completions
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/zsh/vendor-completions/_t/"* ]]
}

@test "check_files accepts the keyring of the keyring package alone" {
  stage
  rmdir "$root/usr/share/t"
  mkdir -p "$root/usr/share/keyrings"
  : >"$root/usr/share/keyrings/zsh-users-deb-archive-keyring.pgp"
  check_built zsh-users-deb-archive-keyring
  [ "$status" -eq 0 ]
  check_built
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/keyrings/zsh-users-deb-archive-keyring.pgp"* ]]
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

@test "check_files refuses a file of another owner" {
  stage
  : >"$root/usr/share/t/f"
  tar_built --owner=t:1000 --group=t:1000
  [ "$status" -eq 1 ]
  [[ $output == *"1000/1000"* ]]
}

@test "check_files refuses a path with .." {
  stage
  : >"$root/usr/share/t/f"
  tar_built --owner=root:0 --group=root:0 --transform 's,^\./usr/share/t/f$,./usr/share/t/../../../etc/f,'
  [ "$status" -eq 1 ]
  [[ $output == *"./usr/share/t/../../../etc/f"* ]]
}

@test "check_control refuses a maintainer script" {
  stage
  printf '#!/bin/sh\n' >"$root/DEBIAN/postinst"
  chmod 755 "$root/DEBIAN/postinst"
  dpkg-deb --root-owner-group --build "$root" "$BATS_TEST_TMPDIR/t.deb" >/dev/null
  run check_control "$BATS_TEST_TMPDIR/t.deb"
  [ "$status" -eq 1 ]
  [[ $output == *"./postinst"* ]]
}

@test "packages_tsv refuses a file name outside pool" {
  sum=$(printf '%064d' 0)
  printf '%s\n' 'Package: pp' 'Version: 1' 'Filename: pool/pp_1_all.deb' "SHA256: $sum" '' \
    'Package: pp' 'Version: 2' 'Filename: pool/../pp_2_all.deb' "SHA256: $sum" >"$BATS_TEST_TMPDIR/Packages"
  run packages_tsv "$BATS_TEST_TMPDIR/Packages"
  [ "$status" -eq 1 ]
  [[ $output == *"malformed entry 2"* ]]
}

@test "drop_withdrawn removes the versions that withdrawn lists" {
  withdrawn_list=$BATS_TEST_TMPDIR/withdrawn
  printf '%s\n' 'p 2' 'q 1 extra' >"$withdrawn_list"
  printf 'p\t1\tpool/p_1_all.deb\taa\np\t2\tpool/p_2_all.deb\tbb\nq\t1\tpool/q_1_all.deb\tcc\n' >"$BATS_TEST_TMPDIR/index.tsv"
  drop_withdrawn "$BATS_TEST_TMPDIR/index.tsv" >"$BATS_TEST_TMPDIR/out.tsv" 2>"$BATS_TEST_TMPDIR/err"
  [ "$(cat "$BATS_TEST_TMPDIR/out.tsv")" = "$(printf 'p\t1\tpool/p_1_all.deb\taa\nq\t1\tpool/q_1_all.deb\tcc')" ]
  [ "$(cat "$BATS_TEST_TMPDIR/err")" = "withdrawn p 2" ]
}

@test "drop_withdrawn keeps every line without the file withdrawn" {
  withdrawn_list=$BATS_TEST_TMPDIR/none
  printf 'p\t1\tpool/p_1_all.deb\taa\n' >"$BATS_TEST_TMPDIR/index.tsv"
  [ "$(drop_withdrawn "$BATS_TEST_TMPDIR/index.tsv")" = "$(cat "$BATS_TEST_TMPDIR/index.tsv")" ]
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
