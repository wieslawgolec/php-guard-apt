#!/usr/bin/env bash
# Regenerate SHA256SUMS and MD5SUMS for published artifacts.
#
# Both files list exactly the same set (every pool artifact + KEY.gpg) so
# `sha256sum -c SHA256SUMS` and `md5sum -c MD5SUMS` (both with
# --ignore-missing for the files absent from a partial download) verify
# whatever the user's tooling can check.
set -euo pipefail

cd "$(dirname "$0")/.."

{
  find pool -type f \( -name '*.deb' -o -name '*.dsc' -o -name '*.tar.*' -o -name '*.tar' \) -print0 \
    | sort -z | xargs -0 sha256sum
  sha256sum KEY.gpg
} > SHA256SUMS

{
  find pool -type f \( -name '*.deb' -o -name '*.dsc' -o -name '*.tar.*' -o -name '*.tar' \) -print0 \
    | sort -z | xargs -0 md5sum
  md5sum KEY.gpg
} > MD5SUMS

echo "Wrote SHA256SUMS and MD5SUMS"
