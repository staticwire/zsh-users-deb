#!/usr/bin/env bash
# Usage: attestations.sh <repo> <commit> <deb>..., with an empty <commit> for any commit of main
# Verifies the build provenance and the SBOM that build.yml of <repo> attested for each <deb>.
set -euo pipefail

repo=$1 commit=$2
shift 2
args=()
if [[ -n $commit ]]; then
  args=(--signer-digest "$commit" --source-digest "$commit")
fi
for deb in "$@"; do
  for type in https://slsa.dev/provenance/v1 https://spdx.dev/Document/v2.3; do
    gh attestation verify "$deb" --repo "$repo" --predicate-type "$type" --deny-self-hosted-runners \
      --signer-workflow "$repo/.github/workflows/build.yml" --source-ref refs/heads/main "${args[@]}" >/dev/null
  done
  echo "Verified ${deb##*/}"
done
