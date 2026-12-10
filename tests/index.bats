#!/usr/bin/env bats

setup() {
  command -v apt-ftparchive >/dev/null || skip "apt-ftparchive is not installed"
  site=$BATS_TEST_TMPDIR/site
  root=$BATS_TEST_TMPDIR/root
  mkdir -p "$site/pool" "$root/DEBIAN" "$root/usr/share/doc/zsh-antigen"
  mkdir -m 700 "$BATS_TEST_TMPDIR/gnupg"
  gpg --batch --no-options --homedir "$BATS_TEST_TMPDIR/gnupg" --dearmor \
    --output "$site/zsh-users-deb-archive-keyring.pgp" keys/zsh-users-deb-archive-keyring.asc
  # shellcheck source=scripts/deb.sh
  . scripts/deb.sh
  SOURCE_DATE_EPOCH=0 assemble_deb "$root" packages/zsh-antigen/control 1 "$site/pool/zsh-antigen_1_all.deb" >/dev/null
}

@test "index.sh writes an archive with by-hash that check-site.sh accepts" {
  run scripts/index.sh "$site"
  [ "$status" -eq 0 ]
  grep -qx 'Acquire-By-Hash: yes' "$site/Release"
  tar -C "$site" -cf "$BATS_TEST_TMPDIR/site.tar" .
  run scripts/check-site.sh "$BATS_TEST_TMPDIR/site.tar" "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
}
