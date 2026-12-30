#!/usr/bin/env bash
#
# scripts/rebuild-indexes.sh
#
# Regenerates the APT indexes of every suite that has a pool directory,
# pool/<suite>/main, and signs them with GPG_PRIVATE_KEY when it is set.
#
# Usage:
#   rebuild-indexes.sh [--pocket NAME]
#
# Suites named <codename>-<pocket> (default pocket: unstable) are the
# daily-build suites; they are marked NotAutomatic (see update-repo.sh).
#
set -euo pipefail

POCKET="unstable"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --pocket) POCKET="${2:?--pocket needs a value}"; shift 2 ;;
    *) echo "rebuild-indexes.sh: unknown argument: $1" >&2; exit 2 ;;
  esac
done

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_DIR"

shopt -s nullglob
suites=( pool/*/main )
shopt -u nullglob
if [[ ${#suites[@]} -eq 0 ]]; then
  echo "ERROR: no pool directories (pool/<suite>/main) found." >&2
  exit 1
fi

for d in "${suites[@]}"; do
  suite="$(basename "$(dirname "$d")")"
  echo "=== Generating indexes for suite: $suite ==="
  if [[ "$suite" == *-"$POCKET" ]]; then
    bash scripts/update-repo.sh "$suite" --not-automatic
  else
    bash scripts/update-repo.sh "$suite"
  fi
done
