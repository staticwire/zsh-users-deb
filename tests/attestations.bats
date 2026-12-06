#!/usr/bin/env bats

setup() {
  mkdir "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$ARGS"
printf '[{"verificationResult":{"statement":{"subject":[{"name":"%s","digest":{"sha256":"%s"}}]}}}]\n' \
  "$ATTESTED" "$(sha256sum "$3" | cut -d' ' -f1)"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/gh"
  export PATH=$BATS_TEST_TMPDIR/bin:$PATH ARGS=$BATS_TEST_TMPDIR/args ATTESTED=p_1_all.deb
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
