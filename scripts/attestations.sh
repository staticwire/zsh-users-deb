#!/usr/bin/env bash
# Usage: attestations.sh [--times <file>] <repo> <commit> <deb>..., with an empty <commit> for any commit of main
# Verifies the provenance and SBOM build.yml of <repo> attested for each <deb>; --times lists their build times.
set -euo pipefail

times=''
if [[ ${1:-} == --times ]]; then
  times=$2
  shift 2
  : >"$times"
fi
repo=$1 commit=$2
shift 2
args=()
if [[ -n $commit ]]; then
  args=(--signer-digest "$commit" --source-digest "$commit")
fi
for deb in "$@"; do
  name=${deb##*/}
  sum=$(sha256sum "$deb" | cut -d' ' -f1)
  for type in https://slsa.dev/provenance/v1 https://spdx.dev/Document/v2.3; do
    result=$(gh attestation verify "$deb" --repo "$repo" --predicate-type "$type" --deny-self-hosted-runners \
      --signer-workflow "$repo/.github/workflows/build.yml@refs/heads/main" --source-ref refs/heads/main \
      "${args[@]}" --format json)
    names=$(jq -r --arg sum "$sum" '.[].verificationResult.statement.subject[] | select(.digest.sha256 == $sum) | .name' \
      <<<"$result")
    if ! grep -qxF -- "$name" <<<"$names"; then
      echo "attestations.sh: no $type attestation names $name" >&2
      exit 1
    fi
    if [[ $type == https://slsa.dev/provenance/v1 ]]; then
      provenance=$result
    fi
  done
  if [[ -n $times ]]; then
    mapfile -t stamps < <(jq -r --arg sum "$sum" --arg name "$name" '.[].verificationResult
      | select(any(.statement.subject[]; .digest.sha256 == $sum and .name == $name))
      | .verifiedTimestamps[]?.timestamp' <<<"$provenance")
    earliest=''
    for stamp in "${stamps[@]}"; do
      t=$(date -u -d "$stamp" +%s)
      if [[ -z $earliest ]] || ((t < earliest)); then
        earliest=$t
      fi
    done
    if [[ -z $earliest ]]; then
      echo "attestations.sh: no verified time for $name" >&2
      exit 1
    fi
    printf '%s\t%s\n' "$name" "$earliest" >>"$times"
  fi
  echo "Verified $name"
done
