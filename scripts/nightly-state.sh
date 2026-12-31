#!/usr/bin/env bash
#
# scripts/nightly-state.sh
#
# Reads and writes the nightly-state file (nightly-state.env in the repository
# root), the durable record of which upstream commit the currently published
# daily build was built from. The nightly workflow uses it to skip a run when
# upstream main is unchanged (scripts/nightly-changed.sh).
#
# Usage:
#   nightly-state.sh show   [--repo-root DIR] [--state-file FILE]
#   nightly-state.sh update --commit SHA --version V --date YYYYMMDD --build N
#                           [--repo-root DIR] [--state-file FILE]
#
#   show    print KEY=VALUE lines on stdout (empty values when no build is
#           recorded yet)
#   update  write the state atomically (tmp file + mv) and fail on a malformed
#           commit SHA or version
#
# The file is committed to the repository next to the packages it describes:
# pool/, SHA256SUMS and the docs, so it is updated by the same commit that
# publishes a daily build.
#
set -euo pipefail

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
DEFAULT_ROOT="$(CDPATH='' cd -- "$(dirname -- "$SCRIPT_PATH")/.." && pwd -P)"

REPO_ROOT="$DEFAULT_ROOT"
STATE_FILE=""
CMD=""

usage() { sed -n '/^# Usage:/,/^#$/p' "$0" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    show|update)  CMD="$1"; shift ;;
    --repo-root)  REPO_ROOT="${2:?--repo-root needs a value}"; shift 2 ;;
    --state-file) STATE_FILE="${2:?--state-file needs a value}"; shift 2 ;;
    --commit)     OPT_COMMIT="${2:-}"; shift 2 ;;
    --version)    OPT_VERSION="${2:-}"; shift 2 ;;
    --date)       OPT_DATE="${2:-}"; shift 2 ;;
    --build)      OPT_BUILD="${2:-}"; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ -n "$CMD" ]] || { echo "ERROR: expected 'show' or 'update'" >&2; usage >&2; exit 2; }
if [[ -z "$STATE_FILE" ]]; then
  STATE_FILE="$REPO_ROOT/nightly-state.env"
fi

# --- show ---------------------------------------------------------------------
if [[ "$CMD" == show ]]; then
  NIGHTLY_LAST_COMMIT=""
  NIGHTLY_LAST_VERSION=""
  NIGHTLY_LAST_DATE=""
  NIGHTLY_LAST_BUILD=""
  # shellcheck disable=SC1090
  [[ -f "$STATE_FILE" ]] && . "$STATE_FILE"
  cat <<EOF
nightly_last_commit=${NIGHTLY_LAST_COMMIT:-}
nightly_last_version=${NIGHTLY_LAST_VERSION:-}
nightly_last_date=${NIGHTLY_LAST_DATE:-}
nightly_last_build=${NIGHTLY_LAST_BUILD:-}
EOF
  exit 0
fi

# --- update -------------------------------------------------------------------
: "${OPT_COMMIT:?update needs --commit}"
: "${OPT_VERSION:?update needs --version}"
: "${OPT_DATE:?update needs --date}"
: "${OPT_BUILD:?update needs --build}"

[[ "$OPT_COMMIT" =~ ^[0-9a-f]{40}$ ]] \
  || { echo "ERROR: --commit must be a full 40-hex sha, got '$OPT_COMMIT'" >&2; exit 1; }
[[ "$OPT_VERSION" =~ ^[0-9][0-9A-Za-z.]*[~+]git[0-9]{8}\.[0-9]+$ ]] \
  || { echo "ERROR: --version must be <base>[~+]git<YYYYMMDD>.<build>, got '$OPT_VERSION'" >&2; exit 1; }
[[ "$OPT_DATE" =~ ^[0-9]{8}$ ]] \
  || { echo "ERROR: --date must be YYYYMMDD, got '$OPT_DATE'" >&2; exit 1; }
[[ "$OPT_BUILD" =~ ^[0-9]+$ ]] \
  || { echo "ERROR: --build must be a number, got '$OPT_BUILD'" >&2; exit 1; }

tmp="$STATE_FILE.tmp.$$"
{
  echo "# nightly-state.env — which upstream commit the published daily build"
  echo "# was built from; see scripts/nightly-state.sh and scripts/nightly-changed.sh."
  echo "# Written by the nightly workflow; committed together with the packages."
  echo "NIGHTLY_LAST_COMMIT=$OPT_COMMIT"
  echo "NIGHTLY_LAST_VERSION=$OPT_VERSION"
  echo "NIGHTLY_LAST_DATE=$OPT_DATE"
  echo "NIGHTLY_LAST_BUILD=$OPT_BUILD"
} > "$tmp"
mv "$tmp" "$STATE_FILE"
echo "nightly state updated: commit=$OPT_COMMIT version=$OPT_VERSION build=$OPT_BUILD"
