#!/usr/bin/env bats

setup() {
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  repo=$BATS_TEST_TMPDIR/repo
  git init -q -b main "$repo"
  git -C "$repo" config user.name test
  git -C "$repo" config user.email test@example.invalid
}

# commit <date>
commit() {
  GIT_AUTHOR_DATE=$1 GIT_COMMITTER_DATE=$1 git -C "$repo" commit -q --allow-empty -m test
}

sha() {
  git -C "$repo" rev-parse HEAD | cut -c1-7
}

@test "tagged commit with a v prefix" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag v1.2.3
  run scripts/version.sh "$repo" 1
  [ "$status" -eq 0 ]
  [ "$output" = "1.2.3+git0.$(sha)-1" ]
}

@test "commits since the nearest tag" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag v0.7.1
  commit 2026-02-01T12:00:00+0000
  commit 2026-02-02T12:00:00+0000
  run scripts/version.sh "$repo" 1
  [ "$output" = "0.7.1+git2.$(sha)-1" ]
}

@test "merge counts the commits of the merged branch" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag 0.36.0
  git -C "$repo" switch -q -c side
  commit 2026-01-16T12:00:00+0000
  commit 2026-01-17T12:00:00+0000
  git -C "$repo" switch -q main
  commit 2026-01-18T12:00:00+0000
  git -C "$repo" merge -q --no-ff -m merge side
  run scripts/version.sh "$repo" 1
  [ "$output" = "0.36.0+git4.$(sha)-1" ]
}

@test "pre-release tag sorts before its release" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag 2.0.0-rc1
  run scripts/version.sh "$repo" 1
  [ "$output" = "2.0.0~rc1+git0.$(sha)-1" ]
}

@test "second revision" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag 1.0
  run scripts/version.sh "$repo" 2
  [ "$output" = "1.0+git0.$(sha)-2" ]
}

@test "seven digits of the hash when git abbreviates it longer" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag 1.0
  mkdir "$BATS_TEST_TMPDIR/bin"
  printf '%s\n' '#!/usr/bin/env bash' "exec $(command -v git) \"\${@/#--short=7/--short=9}\"" >"$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
  PATH=$BATS_TEST_TMPDIR/bin:$PATH run scripts/version.sh "$repo" 1
  [ "$output" = "1.0+git0.$(sha)-1" ]
}

@test "revision that is not a number from 1 fails" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag 1.0
  for revision in 1a 0 3.1 ""; do
    run scripts/version.sh "$repo" "$revision"
    [ "$status" -ne 0 ]
  done
}

@test "no tag fails" {
  commit 2026-01-15T12:00:00+0000
  run scripts/version.sh "$repo" 1
  [ "$status" -ne 0 ]
}

@test "tag without a leading digit fails" {
  commit 2026-01-15T12:00:00+0000
  git -C "$repo" tag release
  run scripts/version.sh "$repo" 1
  [ "$status" -ne 0 ]
}

@test "versions sort above Debian, OBS and their predecessors" {
  command -v dpkg >/dev/null || skip "dpkg is not installed"
  while read -r ours theirs; do
    dpkg --compare-versions "$ours" gt "$theirs"
  done <<'EOF'
0.7.1+git6.85919cd-1 0.7.1-1
0.8.0+git8.e6683f2-1 0.8.0-2
2.3.0+git0.235311d-1 2.2.3-5
2.3.0+git0.235311d-1 2.3.0-9
0.36.0+git186.80894da-1 0.34.0-1+2.567
0.36.0+git10.0123456-1 0.36.0+git9.fedcba9-1
0.36.0+git186.80894da-2 0.36.0+git186.80894da-1
0.36.0+git187.0123456-1 0.36.0+git186.80894da-9
0.37.0+git0.0123456-1 0.36.0+git186.80894da-9
2.0.0+git0.0123456-1 2.0.0~rc1+git5.0123456-1
EOF
}

@test "native commit dated in the future fails" {
  mkdir -p "$repo/scripts" "$repo/packages/k" "$repo/keys"
  cp scripts/package-version.sh "$repo/scripts/"
  echo keys >"$repo/packages/k/native"
  : >"$repo/keys/k"
  git -C "$repo" add .
  commit "$(($(date +%s) + 86400)) +0000"
  run "$repo/scripts/package-version.sh" k "$repo"
  [ "$status" -eq 1 ]
  [[ $output == *"dated in the future"* ]]
}
