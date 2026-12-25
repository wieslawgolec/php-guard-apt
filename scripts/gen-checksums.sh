#!/usr/bin/env bash
# Regenerate SHA256SUMS for published artifacts.
set -euo pipefail

cd "$(dirname "$0")/.."

{
  find pool -type f \( -name '*.deb' -o -name '*.dsc' -o -name '*.tar.*' -o -name '*.tar' \) -print0 \
    | sort -z | xargs -0 sha256sum
  sha256sum KEY.gpg
} > SHA256SUMS

echo "Wrote SHA256SUMS"
