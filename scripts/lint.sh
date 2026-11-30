#!/usr/bin/env bash
# Usage: lint.sh <dir>, as root in debian:sid
# Runs lintian on every .deb in <dir> and fails on errors and warnings.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -qq -y --no-install-recommends lintian >/dev/null

# initial-upload-closes-no-bugs asks for an ITP bug, which only uploads to Debian have.
runuser -u nobody -- lintian --version
runuser -u nobody -- lintian --fail-on error,warning --display-info --pedantic --info \
  --suppress-tags initial-upload-closes-no-bugs "$1"/*.deb
