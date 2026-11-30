#!/usr/bin/env bats

setup() {
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  repo=$BATS_TEST_TMPDIR/repo
  git init -q "$repo"
  git -C "$repo" config user.name test
  git -C "$repo" config user.email test@example.invalid
}

# commit <date>
commit() {
  GIT_AUTHOR_DATE=$1 GIT_COMMITTER_DATE=$1 git -C "$repo" commit -q --allow-empty -m test
}

sha() {
  git -C "$repo" rev-parse --short=7 HEAD
}

@test "tag with a v prefix" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag v1.2.3
  run scripts/version.sh "$repo"
  [ "$status" -eq 0 ]
  [ "$output" = "1.2.3+git20260115.$(sha)-1" ]
}

@test "commit date in UTC" {
  commit 2026-01-15T23:30:00-0500
  git -C "$repo" tag 0.36.0
  run scripts/version.sh "$repo"
  [ "$output" = "0.36.0+git20260116.$(sha)-1" ]
}

@test "nearest tag behind the commit" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag v0.7.1
  commit 2026-02-01T12:00:00+0000
  run scripts/version.sh "$repo"
  [ "$output" = "0.7.1+git20260201.$(sha)-1" ]
}

@test "pre-release tag sorts before its release" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag 2.0.0-rc1
  run scripts/version.sh "$repo"
  [ "$output" = "2.0.0~rc1+git20260115.$(sha)-1" ]
}

@test "no tag fails" {
  commit 2026-01-15T12:00:00+0000
  run scripts/version.sh "$repo"
  [ "$status" -ne 0 ]
}

@test "tag without a leading digit fails" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag release
  run scripts/version.sh "$repo"
  [ "$status" -ne 0 ]
}

@test "versions sort above Debian and OBS" {
  command -v dpkg >/dev/null || skip "dpkg is not installed"
  while read -r ours theirs; do
    dpkg --compare-versions "$ours" gt "$theirs"
  done <<'EOF'
0.7.1+git20250624.85919cd-1 0.7.1-1
0.8.0+git20261101.0123456-1 0.8.0-2
2.3.0+git20261009.c174a65-1 2.2.3-5
0.36.0+git20261120.0123456-1 0.34.0-1+2.567
0.9.0+git20270101.0123456-1 0.9.0-1
EOF
}
