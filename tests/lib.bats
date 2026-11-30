#!/usr/bin/env bats

setup() {
  # shellcheck source=scripts/lib.sh
  . scripts/lib.sh
  DEST=$BATS_TEST_TMPDIR/root PKG=pkg UPSTREAM=owner/repo COMMIT=0123456789abcdef0123456789abcdef01234567
}

@test "header_comment strips the comment between the rules" {
  printf '%s\n' '#!/usr/bin/env zsh' '####################' '#' '# Copyright (c) 2009 A' '#' \
    '# Text.' '#' '####################' 'code' >"$BATS_TEST_TMPDIR/f"
  run header_comment "$BATS_TEST_TMPDIR/f"
  [ "$output" = "$(printf '%s\n' 'Copyright (c) 2009 A' '' 'Text.')" ]
}

@test "copyright_lines skips copyright in running text" {
  printf 'Copyright (c) 2013 A\nCopyright \302\251 B\n   copyright notice, this list\n' >"$BATS_TEST_TMPDIR/f"
  run copyright_lines "$BATS_TEST_TMPDIR/f"
  [ "$output" = "$(printf '%s\n' '2013 A' 'B')" ]
}

@test "copyright_dep5 writes copyright-format 1.0" {
  printf '%s\n' 'Copyright (c) 2013 A' '' 'Permission is granted.' >"$BATS_TEST_TMPDIR/LICENSE"
  copyright_dep5 Expat "$(printf '%s\n' '2013 A' '2016 B')" "$BATS_TEST_TMPDIR/LICENSE"
  expected=$(
    cat <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: repo
Upstream-Contact: https://github.com/owner/repo/issues
Source: https://github.com/owner/repo
Comment: Unofficial build of commit 0123456789abcdef0123456789abcdef01234567
 from https://github.com/staticwire/zsh-users-deb

Files: *
Copyright: 2013 A
 2016 B
License: Expat
 Copyright (c) 2013 A
 .
 Permission is granted.
EOF
  )
  [ "$(cat "$DEST/usr/share/doc/pkg/copyright")" = "$expected" ]
}

@test "check_license refuses a changed file" {
  printf 'text\n' >"$BATS_TEST_TMPDIR/f"
  run check_license "$BATS_TEST_TMPDIR/f" 0000000000000000000000000000000000000000000000000000000000000000
  [ "$status" -ne 0 ]
  run check_license "$BATS_TEST_TMPDIR/f" "$(sha256sum "$BATS_TEST_TMPDIR/f" | cut -d' ' -f1)"
  [ "$status" -eq 0 ]
}
