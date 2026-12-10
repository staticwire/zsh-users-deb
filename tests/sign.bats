#!/usr/bin/env bats

setup() {
  export GNUPGHOME=$BATS_TEST_TMPDIR/gnupg
  mkdir -m 700 "$GNUPGHOME"
  site=$BATS_TEST_TMPDIR/site
  mkdir "$site"
  printf 'Date: test\n' >"$site/Release"
  export ARCHIVE_KEY=$BATS_TEST_TMPDIR/public.asc
  # shellcheck source=scripts/archive.sh
  . scripts/archive.sh
}

teardown() {
  gpgconf --kill all
}

make_key() {
  gpg --batch --quiet --passphrase '' --quick-generate-key "test $1 <test@example.invalid>" ed25519 cert "${3:-10y}"
  primary=$(gpg --batch --with-colons --list-keys "test $1" | awk -F: '$1 == "fpr" { print $10; exit }')
  gpg --batch --quiet --passphrase '' --quick-add-key "$primary" ed25519 sign "$2"
  sub=$(gpg --batch --with-colons --list-keys "$primary" |
    awk -F: '$1 == "sub" { s = 1; next } s && $1 == "fpr" { print $10; exit }')
}

export_public() {
  gpg --batch --armor --export "$1" >"$ARCHIVE_KEY"
}

export_secret_subkey() {
  APT_SIGNING_KEY=$(gpg --batch --armor --export-secret-subkeys "$sub!")
  export APT_SIGNING_KEY
}

revoke_subkey() {
  printf 'key 1\nrevkey\ny\n1\n\ny\nsave\n' |
    gpg --batch --passphrase '' --pinentry-mode loopback --command-fd 0 --status-fd 2 --edit-key "$primary" 2>/dev/null
}

serve_index() {
  local file
  printf '%s\n' "${@:-Package: p}" >"$site/Packages"
  gzip -9nk "$site/Packages"
  {
    echo 'SHA256:'
    for file in Packages Packages.gz; do
      echo " $(sha256sum <"$site/$file" | cut -d' ' -f1) $(wc -c <"$site/$file") $file"
    done
  } >"$site/Release"
  scripts/sign.sh "$site" >/dev/null
  mkdir "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/out"
  cat >"$BATS_TEST_TMPDIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
for ((i = 1; i < $#; i++)); do
  if [[ ${!i} == --output ]]; then
    j=$((i + 1))
    out=${!j}
  fi
done
url=${!#}
cp "$SITE/${url##*/}" "$out" || exit 22
if [[ " $* " == *" --write-out "* ]]; then
  printf 200
fi
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  export SITE=$site PATH=$BATS_TEST_TMPDIR/bin:$PATH
}

@test "sign.sh signs with the subkey the public key holds" {
  make_key a 1y
  export_public "$primary"
  export_secret_subkey
  run scripts/sign.sh "$site"
  [ "$status" -eq 0 ]
  gpg --batch --dearmor --output "$BATS_TEST_TMPDIR/public.pgp" "$ARCHIVE_KEY"
  gpgv --status-fd 1 --keyring "$BATS_TEST_TMPDIR/public.pgp" "$site/InRelease" | grep -q "^\[GNUPG:\] VALIDSIG $sub "
}

@test "sign.sh refuses the secret primary key" {
  make_key a 1y
  export_public "$primary"
  APT_SIGNING_KEY=$(gpg --batch --armor --export-secret-keys "$primary")
  export APT_SIGNING_KEY
  run scripts/sign.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *"secret primary key"* ]]
}

@test "sign.sh refuses a public key without the subkey" {
  make_key a 1y
  gpg --batch --armor --export-options export-minimal --export "$primary!" >"$ARCHIVE_KEY"
  export_secret_subkey
  run scripts/sign.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *"does not hold subkey $sub"* ]]
  [ ! -e "$site/InRelease" ]
}

@test "sign.sh refuses a subkey revoked in the public key" {
  make_key a 1y
  export_secret_subkey
  revoke_subkey
  export_public "$primary"
  run scripts/sign.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *"revoked, expired or cannot sign"* ]]
}

@test "sign.sh refuses a renewed secret subkey with the old public key" {
  make_key a 30d
  export_public "$primary"
  gpg --batch --quiet --passphrase '' --quick-set-expire "$primary" 2y "$sub"
  export_secret_subkey
  run scripts/sign.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *"update both"* ]]
}

@test "fetch_index reads an index signed by the subkey" {
  make_key a 1y
  export_public "$primary"
  export_secret_subkey
  serve_index
  run fetch_index https://example.invalid "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
  cmp "$site/Packages" "$BATS_TEST_TMPDIR/out/Packages"
}

@test "fetch_index refuses an index signed by a subkey revoked in the public key" {
  make_key a 1y
  export_public "$primary"
  export_secret_subkey
  serve_index
  revoke_subkey
  export_public "$primary"
  run fetch_index https://example.invalid "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 1 ]
  [[ $output == *"not a good signature"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/out/Packages" ]
}

@test "site.sh refuses a version that does not sort above the published one" {
  command -v dpkg-deb >/dev/null || skip "dpkg-deb is not installed"
  make_key a 1y
  export_public "$primary"
  export_secret_subkey
  serve_index 'Package: zsh-autosuggestions' 'Version: 2' 'Filename: pool/zsh-autosuggestions_2_all.deb' \
    "SHA256: $(printf '%064d' 0)"
  # shellcheck source=scripts/deb.sh
  . scripts/deb.sh
  root=$BATS_TEST_TMPDIR/root
  mkdir -p "$root/DEBIAN" "$root/usr/share/doc/zsh-autosuggestions" "$BATS_TEST_TMPDIR/debs"
  SOURCE_DATE_EPOCH=0 assemble_deb "$root" packages/zsh-autosuggestions/control 1 \
    "$BATS_TEST_TMPDIR/debs/zsh-autosuggestions_1_all.deb" >/dev/null
  run scripts/site.sh https://example.invalid "$BATS_TEST_TMPDIR/debs" "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 1 ]
  [[ $output == *"does not sort above the published 2"* ]]
}

@test "site.sh keeps the published Packages and Packages.gz under by-hash" {
  command -v dpkg-deb >/dev/null || skip "dpkg-deb is not installed"
  make_key a 1y
  export_public "$primary"
  export_secret_subkey
  # shellcheck source=scripts/deb.sh
  . scripts/deb.sh
  root=$BATS_TEST_TMPDIR/root
  mkdir -p "$root/DEBIAN" "$root/usr/share/doc/zsh-autosuggestions" "$BATS_TEST_TMPDIR/debs"
  SOURCE_DATE_EPOCH=0 assemble_deb "$root" packages/zsh-autosuggestions/control 1 \
    "$site/zsh-autosuggestions_1_all.deb" >/dev/null
  serve_index 'Package: zsh-autosuggestions' 'Version: 1' 'Filename: pool/zsh-autosuggestions_1_all.deb' \
    "SHA256: $(sha256sum <"$site/zsh-autosuggestions_1_all.deb" | cut -d' ' -f1)"
  run scripts/site.sh https://example.invalid "$BATS_TEST_TMPDIR/debs" "$BATS_TEST_TMPDIR/new"
  [ "$status" -eq 0 ]
  for file in Packages Packages.gz; do
    cmp "$site/$file" "$BATS_TEST_TMPDIR/new/by-hash/SHA256/$(sha256sum <"$site/$file" | cut -d' ' -f1)"
    cmp "$site/$file" "$BATS_TEST_TMPDIR/new/by-hash/SHA512/$(sha512sum <"$site/$file" | cut -d' ' -f1)"
  done
}

@test "key-expiry.sh passes a signing subkey with a year left" {
  make_key a 1y
  export_public "$primary"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 0 ]
}

@test "key-expiry.sh fails 60 days before the signing subkey expires" {
  make_key a 30d
  export_public "$primary"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 1 ]
  [[ $output == *"in 29 days"* || $output == *"in 30 days"* ]]
}

@test "key-expiry.sh fails 30 days before the primary key expires" {
  make_key a 1y 20d
  export_public "$primary"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 1 ]
  [[ $output == *"the primary key"*"renew it"* ]]
}

@test "key-expiry.sh passes a new signing subkey beside one with a month left" {
  make_key a 30d
  gpg --batch --quiet --passphrase '' --quick-add-key "$primary" ed25519 sign 1y
  export_public "$primary"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 0 ]
}

@test "key-expiry.sh fails 14 days before the older of two signing subkeys expires" {
  make_key a 10d
  gpg --batch --quiet --passphrase '' --quick-add-key "$primary" ed25519 sign 1y
  export_public "$primary"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 1 ]
  [[ $output == *"subkey $sub "*"revoke this one"* ]]
}

@test "key-expiry.sh passes once the older signing subkey is revoked" {
  make_key a 10d
  gpg --batch --quiet --passphrase '' --quick-add-key "$primary" ed25519 sign 1y
  revoke_subkey
  export_public "$primary"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 0 ]
}

@test "key-expiry.sh fails without a usable signing subkey" {
  make_key a 1y
  gpg --batch --armor --export-options export-minimal --export "$primary!" >"$ARCHIVE_KEY"
  run scripts/key-expiry.sh "$ARCHIVE_KEY"
  [ "$status" -eq 1 ]
  [[ $output == *"no usable signing subkey"* ]]
}
