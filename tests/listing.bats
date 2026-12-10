#!/usr/bin/env bats

setup() {
  site=$BATS_TEST_TMPDIR/site
  mkdir -p "$site/pool" "$site/by-hash/SHA256"
  printf 'inrelease\n' >"$site/InRelease"
  printf 'packages\n' >"$site/Packages"
  printf 'release\n' >"$site/Release"
  truncate -s 3000 "$site/pool/zsh-antigen_1+git2_all.deb"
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

@test "listing.sh shows the size of each file" {
  scripts/listing.sh "$site"
  grep -qxF '<tr><td><a href="Release">Release</a></td><td>8</td></tr>' "$site/index.html"
  grep -qxF '<tr><td><a href="pool/">pool/</a></td><td>-</td></tr>' "$site/index.html"
  grep -qxF '<tr><td><a href="zsh-antigen_1+git2_all.deb">zsh-antigen_1+git2_all.deb</a></td><td>3.0K</td></tr>' \
    "$site/pool/index.html"
}

@test "listing.sh links the parent below the root" {
  scripts/listing.sh "$site"
  grep -qxF '<tr><td><a href="../">../</a></td><td>-</td></tr>' "$site/pool/index.html"
  grep -qxF '<tr><td><a href="../">../</a></td><td>-</td></tr>' "$site/by-hash/SHA256/index.html"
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
