#!/usr/bin/env bash
# Usage: attestations.sh <repo> <commit> <deb>..., with an empty <commit> for any commit of main
# Verifies the build provenance and the SBOM that build.yml of <repo> attested for each <deb> under its file name.
set -euo pipefail

repo=$1 commit=$2
shift 2
args=()
if [[ -n $commit ]]; then
  args=(--signer-digest "$commit" --source-digest "$commit")
fi
for deb in "$@"; do
  sum=$(sha256sum "$deb" | cut -d' ' -f1)
  for type in https://slsa.dev/provenance/v1 https://spdx.dev/Document/v2.3; do
    names=$(gh attestation verify "$deb" --repo "$repo" --predicate-type "$type" --deny-self-hosted-runners \
      --signer-workflow "$repo/.github/workflows/build.yml@refs/heads/main" --source-ref refs/heads/main \
      "${args[@]}" --format json |
      jq -r --arg sum "$sum" '.[].verificationResult.statement.subject[] | select(.digest.sha256 == $sum) | .name')
    if ! grep -qxF -- "${deb##*/}" <<<"$names"; then
      echo "attestations.sh: no $type attestation names ${deb##*/}" >&2
      exit 1
    fi
  done
  echo "Verified ${deb##*/}"
done
