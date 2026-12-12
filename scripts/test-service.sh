#!/usr/bin/env bash
# Install a formula from source and run its test block, locally.
#
# Usage: ./scripts/test-service.sh <formula-name>
#   e.g. ./scripts/test-service.sh octavo-deck
set -euo pipefail

FORMULA="${1:?usage: $0 <formula-name>}"
TAP="coetzeestroom/octavo"

echo "==> Tapping (if needed)"
brew tap "${TAP}" 2>/dev/null || true

echo "==> Uninstalling any existing build"
brew uninstall --force "${TAP}/${FORMULA}" 2>/dev/null || true

echo "==> Installing from source"
HOMEBREW_NO_AUTO_UPDATE=1 brew install --build-from-source "${TAP}/${FORMULA}"

echo "==> Running formula tests"
brew test "${TAP}/${FORMULA}"

echo "==> Start it with: brew services start ${FORMULA}"
