#!/usr/bin/env bats

setup() {
  mkdir "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$ARGS"
printf '[{"verificationResult":{"statement":{"subject":[{"name":"%s","digest":{"sha256":"%s"}}]},"verifiedTimestamps":[%s]}}]\n' \
  "$ATTESTED" "$(sha256sum "$3" | cut -d' ' -f1)" "$STAMPS"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/gh"
  export PATH=$BATS_TEST_TMPDIR/bin:$PATH ARGS=$BATS_TEST_TMPDIR/args ATTESTED=p_1_all.deb
  export STAMPS='{"type":"Tlog","timestamp":"2026-12-02T22:39:49Z"},{"type":"Tlog","timestamp":"2026-11-30T15:59:07+05:00"}'
  printf 'deb\n' >"$BATS_TEST_TMPDIR/p_1_all.deb"
}

@test "attestations.sh accepts a package under the name build.yml of main attested" {
  run scripts/attestations.sh o/r "" "$BATS_TEST_TMPDIR/p_1_all.deb"
  [ "$status" -eq 0 ]
  [ "$(grep -c -- '--signer-workflow o/r/.github/workflows/build.yml@refs/heads/main ' "$ARGS")" -eq 2 ]
}

@test "attestations.sh refuses a package under a name other than the attested one" {
  cp "$BATS_TEST_TMPDIR/p_1_all.deb" "$BATS_TEST_TMPDIR/p_2_all.deb"
  run scripts/attestations.sh o/r "" "$BATS_TEST_TMPDIR/p_2_all.deb"
  [ "$status" -eq 1 ]
  [[ $output == *"attestation names p_2_all.deb"* ]]
}

@test "attestations.sh --times writes the earliest verified time of each package" {
  run scripts/attestations.sh --times "$BATS_TEST_TMPDIR/built" o/r "" "$BATS_TEST_TMPDIR/p_1_all.deb"
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/built")" = $'p_1_all.deb\t1796036347' ]
}

@test "attestations.sh --times writes an empty file without packages" {
  run scripts/attestations.sh --times "$BATS_TEST_TMPDIR/built" o/r ""
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/built" ]
  [ ! -s "$BATS_TEST_TMPDIR/built" ]
}

@test "attestations.sh --times refuses a provenance without a verified time" {
  STAMPS=''
  run scripts/attestations.sh --times "$BATS_TEST_TMPDIR/built" o/r "" "$BATS_TEST_TMPDIR/p_1_all.deb"
  [ "$status" -eq 1 ]
  [[ $output == *"attestations.sh: no verified time for p_1_all.deb"* ]]
}
