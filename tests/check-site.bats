#!/usr/bin/env bats

setup() {
  site=$BATS_TEST_TMPDIR/site
  mkdir -p "$site/pool"
  printf 'deb\n' >"$site/pool/zsh-antigen_1_all.deb"
  mkdir -m 700 "$BATS_TEST_TMPDIR/gnupg"
  gpg --batch --no-options --homedir "$BATS_TEST_TMPDIR/gnupg" --dearmor \
    --output "$site/zsh-users-deb-archive-keyring.pgp" keys/zsh-users-deb-archive-keyring.asc
  deb=$site/pool/zsh-antigen_1_all.deb
  printf '%s\n' 'Package: zsh-antigen' 'Version: 1' 'Architecture: all' 'Filename: pool/zsh-antigen_1_all.deb' \
    "Size: $(stat -c %s "$deb")" "SHA256: $(sha256sum <"$deb" | cut -d' ' -f1)" \
    "SHA512: $(sha512sum <"$deb" | cut -d' ' -f1)" >"$site/Packages"
  gzip -9nk "$site/Packages"
  # shellcheck source=scripts/archive.sh
  . scripts/archive.sh
  by_hash "$site/Packages" "$site"
  by_hash "$site/Packages.gz" "$site"
  now=$(date +%s)
}

# release <date> <valid until>, in seconds since the epoch
release() {
  local sum file day='+%a, %d %b %Y %H:%M:%S +0000'
  {
    echo 'Acquire-By-Hash: yes'
    echo "Date: $(LC_ALL=C date -u -d "@$1" "$day")"
    echo 'Description: Unofficial Debian packages of zsh-users projects'
    echo 'Label: zsh-users-deb'
    echo 'Origin: zsh-users-deb'
    echo 'Suite: zsh-users-deb'
    echo "Valid-Until: $(LC_ALL=C date -u -d "@$2" "$day")"
    for sum in sha256sum sha512sum; do
      echo "SHA${sum:3:3}:"
      for file in Packages Packages.gz; do
        echo " $($sum <"$site/$file" | cut -d' ' -f1) $(stat -c %s "$site/$file") $file"
      done
    done
  } >"$site/Release"
}

check() {
  tar -C "$site" -cf "$BATS_TEST_TMPDIR/site.tar" .
  run scripts/check-site.sh "$BATS_TEST_TMPDIR/site.tar" "$BATS_TEST_TMPDIR/out"
}

@test "check-site.sh accepts an index that covers the pool" {
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 0 ]
  cmp "$site/Release" "$BATS_TEST_TMPDIR/out/Release"
}

@test "check-site.sh refuses a symbolic link before it unpacks" {
  release $((now - 60)) $((now - 60 + 1209600))
  ln -s /etc "$site/pool/zsh-antigen_2_all.deb"
  check
  [ "$status" -eq 1 ]
  [[ $output == *"holds lrwx"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/out" ]
}

@test "check-site.sh refuses a field of Release that apt-ftparchive.conf does not set" {
  release $((now - 60)) $((now - 60 + 1209600))
  echo 'Signed-By: 0000000000000000000000000000000000000000' >>"$site/Release"
  check
  [ "$status" -eq 1 ]
  [[ $output == *"fields of Release"* ]]
}

@test "check-site.sh refuses a Release dated in the future" {
  release $((now + 3600)) $((now + 3600 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"in the future"* ]]
}

@test "check-site.sh refuses a Release dated more than an hour ago" {
  release $((now - 7200)) $((now - 7200 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"more than an hour ago"* ]]
}

@test "check-site.sh refuses a version that withdrawn lists" {
  release $((now - 60)) $((now - 60 + 1209600))
  printf '%s\n' 'zsh-antigen 2' 'zsh-antigen 1' >"$BATS_TEST_TMPDIR/withdrawn"
  export WITHDRAWN=$BATS_TEST_TMPDIR/withdrawn
  check
  [ "$status" -eq 1 ]
  [[ $output == *"pool/zsh-antigen_1_all.deb, which withdrawn names"* ]]
}

@test "check-site.sh refuses a Valid-Until past the ValidTime of apt-ftparchive.conf" {
  release $((now - 60)) $((now - 60 + 2 * 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"not 1209600 seconds after"* ]]
}

@test "check-site.sh refuses a Packages.gz that does not unpack to Packages" {
  printf 'Package: zsh-antigen\n' | gzip -9n >"$site/Packages.gz"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"does not unpack to Packages"* ]]
}

@test "check-site.sh accepts an earlier Packages under by-hash" {
  printf 'Package: zsh-antigen\n' >"$BATS_TEST_TMPDIR/Packages"
  by_hash "$BATS_TEST_TMPDIR/Packages" "$site"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 0 ]
}

@test "check-site.sh refuses a by-hash without Packages.gz" {
  rm "$site/by-hash/SHA512/$(sha512sum <"$site/Packages.gz" | cut -d' ' -f1)"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"by-hash/SHA512 holds no copy of Packages.gz"* ]]
}

@test "check-site.sh refuses a file in by-hash that its hash does not name" {
  printf 'x\n' >"$site/by-hash/SHA256/$(printf '%064d' 0)"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"by-hash/SHA256/$(printf '%064d' 0) is not named by its SHA256"* ]]
}

@test "check-site.sh refuses a package that differs from its entry in Packages" {
  printf 'bad\n' >"$site/pool/zsh-antigen_1_all.deb"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"does not match its entry"* ]]
}

@test "check-site.sh refuses a package that Packages does not list" {
  printf 'deb\n' >"$site/pool/zsh-antigen_2_all.deb"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"does not list each file"* ]]
}

@test "check-site.sh refuses a key file other than the key in keys/" {
  printf 'key\n' >"$site/zsh-users-deb-archive-keyring.pgp"
  release $((now - 60)) $((now - 60 + 1209600))
  check
  [ "$status" -eq 1 ]
  [[ $output == *"not the key in keys/"* ]]
}
