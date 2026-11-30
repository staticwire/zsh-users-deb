#!/usr/bin/env bash
# Usage: build.sh <package> <clone> <outdir> [<extra>], with REVISION as build-deb.sh takes it
# Runs build-deb.sh in the build image: no network, read-only root, no capabilities.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
pkg=$1 src=$(realpath "$2") out=$3 extra=${4:-}
docker=${DOCKER:-docker}
image=${IMAGE:-zsh-users-deb-build}

mkdir -p "$out"
out=$(realpath "$out")

args=(
  --rm --network none --read-only
  --tmpfs "/tmp:rw,noexec,nosuid,nodev,size=1g"
  --cap-drop ALL --security-opt no-new-privileges
  --user "$(id -u):$(id -g)" --env HOME=/tmp --env "REVISION=${REVISION:-1}"
  --volume "$root:/repo:ro" --volume "$src:/src:ro" --volume "$out:/out"
)
cmd=(/repo/scripts/build-deb.sh "$pkg" /src /out)
if [[ -n $extra ]]; then
  args+=(--volume "$(realpath "$extra"):/extra:ro")
  cmd+=(/extra)
fi

"$docker" run "${args[@]}" "$image" "${cmd[@]}"
