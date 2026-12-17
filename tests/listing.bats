#!/usr/bin/env bats

setup() {
  site=$BATS_TEST_TMPDIR/site
  mkdir -p "$site/pool" "$site/by-hash/SHA256"
  printf 'inrelease\n' >"$site/InRelease"
  printf 'packages\n' >"$site/Packages"
  printf 'Date: Wed, 16 Dec 2026 18:06:20 UTC\n' >"$site/Release"
  ar_head 1796030203 >"$site/pool/zsh-antigen_1+git2_all.deb"
  truncate -s 3000 "$site/pool/zsh-antigen_1+git2_all.deb"
}

ar_head() {
  printf '!<arch>\n%-16s%-12s%-6s%-6s%-8s%-10s`\n2.0\n' debian-binary "$1" 0 0 100644 4
}

links() {
  grep -o 'href="[^"]*"' "$1" | tr '\n' ' '
}

@test "listing.sh writes a page into every directory" {
  run scripts/listing.sh "$site"
  [ "$status" -eq 0 ]
  [ -f "$site/index.html" ]
  [ -f "$site/pool/index.html" ]
  [ -f "$site/by-hash/index.html" ]
  [ -f "$site/by-hash/SHA256/index.html" ]
}

@test "listing.sh lists directories first, then files, and no page" {
  scripts/listing.sh "$site"
  scripts/listing.sh "$site"
  [ "$(links "$site/index.html")" = 'href="by-hash/" href="pool/" href="InRelease" href="Packages" href="Release" ' ]
}

@test "listing.sh shows the date and the size of each file" {
  scripts/listing.sh "$site"
  grep -qxF '<tr><th>Name</th><th>Modified (UTC)</th><th>Size</th></tr>' "$site/index.html"
  grep -qxF '<tr><td><a href="Release">Release</a></td><td>2026-12-16 18:06</td><td>36</td></tr>' "$site/index.html"
  grep -qxF '<tr><td><a href="pool/">pool/</a></td><td>-</td><td>-</td></tr>' "$site/index.html"
  grep -qxF '<tr><td><a href="zsh-antigen_1+git2_all.deb">zsh-antigen_1+git2_all.deb</a></td><td>2026-11-30 09:16</td><td>3.0K</td></tr>' \
    "$site/pool/index.html"
}

@test "listing.sh dates a package by its SOURCE_DATE_EPOCH" {
  command -v dpkg-deb >/dev/null || skip "dpkg-deb is not installed"
  root=$BATS_TEST_TMPDIR/root
  mkdir -p "$root/DEBIAN"
  printf '%s\n' 'Package: t' 'Version: 1' 'Architecture: all' 'Maintainer: t <t@example.invalid>' 'Description: t' \
    >"$root/DEBIAN/control"
  SOURCE_DATE_EPOCH=1767225599 dpkg-deb --root-owner-group --build "$root" "$site/pool/t_1_all.deb" >/dev/null
  scripts/listing.sh "$site"
  grep -qF '<a href="t_1_all.deb">t_1_all.deb</a></td><td>2025-12-31 23:59</td>' "$site/pool/index.html"
}

@test "listing.sh dates a package by its build time" {
  printf 'zsh-antigen_1+git2_all.deb\t1796251189\n' >"$BATS_TEST_TMPDIR/built"
  scripts/listing.sh "$site" "$BATS_TEST_TMPDIR/built"
  grep -qF '<a href="zsh-antigen_1+git2_all.deb">zsh-antigen_1+git2_all.deb</a></td><td>2026-12-02 22:39</td>' \
    "$site/pool/index.html"
}

@test "listing.sh refuses a package without a build time" {
  printf 'other_1_all.deb\t1796251189\n' >"$BATS_TEST_TMPDIR/built"
  run scripts/listing.sh "$site" "$BATS_TEST_TMPDIR/built"
  [ "$status" -eq 1 ]
  [[ $output == *"listing.sh: $BATS_TEST_TMPDIR/built has no build time for zsh-antigen_1+git2_all.deb"* ]]
}

@test "listing.sh refuses a package without an ar header" {
  truncate -s 3000 "$site/pool/t_1_all.deb"
  run scripts/listing.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *"listing.sh: cannot read the date of $site/pool/t_1_all.deb"* ]]
}

@test "listing.sh refuses a Release without a Date" {
  printf 'Origin: t\n' >"$site/Release"
  run scripts/listing.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *"listing.sh: $site/Release has no Date"* ]]
}

@test "listing.sh links the parent below the root" {
  scripts/listing.sh "$site"
  grep -qxF '<tr><td><a href="../">../</a></td><td>-</td><td>-</td></tr>' "$site/pool/index.html"
  grep -qxF '<tr><td><a href="../">../</a></td><td>-</td><td>-</td></tr>' "$site/by-hash/SHA256/index.html"
  [ "$(links "$site/by-hash/SHA256/index.html")" = 'href="../" ' ]
}

@test "listing.sh titles each page with its path" {
  scripts/listing.sh "$site"
  grep -qxF '<title>Index of /zsh-users-deb/</title>' "$site/index.html"
  grep -qxF '<title>Index of /zsh-users-deb/by-hash/SHA256/</title>' "$site/by-hash/SHA256/index.html"
  grep -qxF '<h1>Index of /zsh-users-deb/by-hash/SHA256/</h1>' "$site/by-hash/SHA256/index.html"
}

@test "listing.sh forbids scripts before the style" {
  scripts/listing.sh "$site"
  csp=$(grep -nxF "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'\">" \
    "$site/pool/index.html" | cut -d: -f1)
  style=$(grep -nxF '<style>' "$site/pool/index.html" | cut -d: -f1)
  [ "$csp" -lt "$style" ]
}

@test "listing.sh refuses a name with markup" {
  : >"$site/pool/x<b>.deb"
  run scripts/listing.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *'listing.sh: refusing the name x<b>.deb'* ]]
}

@test "listing.sh refuses a name with a newline" {
  : >"$site/pool/"$'x\n<b>.deb'
  run scripts/listing.sh "$site"
  [ "$status" -eq 1 ]
  [[ $output == *'listing.sh: refusing the name x'* ]]
}
