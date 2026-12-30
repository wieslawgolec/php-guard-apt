#!/usr/bin/env bash
#
# scripts/nightly-changed.sh
#
# Decides whether the nightly workflow needs to build. A build happens when
# the upstream commit given on the command line differs from the commit the
# currently published daily build was built from (nightly-state.env); the
# scheduled run therefore does nothing, and commits nothing, on days when
# upstream main is unchanged.
#
# A build also happens when the state and the pools disagree, so the unstable
# suites can never go stale or empty:
#   - no state recorded yet (first run, or the file was lost)  -> build
#   - state records a build but the unstable pools are empty   -> build
#     (someone removed the packages without updating the state)
#   - --force is given (manual run)                            -> build
#
# Usage:
#   nightly-changed.sh --head-commit SHA [--repo-root DIR] [--state-file FILE]
#                      [--pocket NAME] [--force] [--print-metadata]
#
# Output: with --print-metadata, KEY=VALUE lines (for $GITHUB_OUTPUT):
#   build_needed=true|false     whether the build and publish jobs should run
#   head_commit=SHA             the upstream commit to build (if building)
#   last_commit=SHA             the commit of the published build, if any
#   last_version=V              the version of the published build, if any
#   reason=...                  why a build is (not) needed
#
set -euo pipefail

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
DEFAULT_ROOT="$(CDPATH='' cd -- "$(dirname -- "$SCRIPT_PATH")/.." && pwd -P)"

HEAD_COMMIT=""
REPO_ROOT="$DEFAULT_ROOT"
STATE_FILE=""
POCKET="unstable"
FORCE=0
PRINT_METADATA=0

usage() { sed -n '/^# Usage:/,/^#$/p' "$0" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --head-commit) HEAD_COMMIT="${2:?--head-commit needs a value}"; shift 2 ;;
    --repo-root)   REPO_ROOT="${2:?--repo-root needs a value}"; shift 2 ;;
    --state-file)  STATE_FILE="${2:?--state-file needs a value}"; shift 2 ;;
    --pocket)      POCKET="${2:?--pocket needs a value}"; shift 2 ;;
    --force)       FORCE=1; shift ;;
    --print-metadata) PRINT_METADATA=1; shift ;;
    -h|--help)     usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ "$HEAD_COMMIT" =~ ^[0-9a-f]{40}$ ]] \
  || { echo "ERROR: --head-commit must be a full 40-hex sha, got '${HEAD_COMMIT:-}'" >&2; exit 2; }
[[ "$POCKET" =~ ^[a-z0-9]+$ ]] \
  || { echo "ERROR: --pocket must be [a-z0-9]+, got '$POCKET'" >&2; exit 2; }
if [[ -z "$STATE_FILE" ]]; then
  STATE_FILE="$REPO_ROOT/nightly-state.env"
fi

state="$(bash "$(dirname "$SCRIPT_PATH")/nightly-state.sh" show --state-file "$STATE_FILE")"
last_commit="$(sed -n 's/^nightly_last_commit=//p' <<< "$state")"
last_version="$(sed -n 's/^nightly_last_version=//p' <<< "$state")"

# Packages of the currently published daily build, across all suites.
shopt -s nullglob
pools=( "$REPO_ROOT"/pool/*-"$POCKET"/main )
debs=()
for d in "${pools[@]}"; do
  debs+=( "$d"/*.deb )
done
shopt -u nullglob

if [[ "$FORCE" -eq 1 ]]; then
  build_needed=true
  reason="forced build requested"
elif [[ -z "$last_commit" ]]; then
  build_needed=true
  reason="no daily build recorded yet"
elif [[ ${#debs[@]} -eq 0 ]]; then
  build_needed=true
  reason="state records ${last_version:-a build}, but the '*-$POCKET' pools are empty"
elif [[ "$last_commit" != "$HEAD_COMMIT" ]]; then
  build_needed=true
  reason="upstream changed: ${last_commit:0:12} -> ${HEAD_COMMIT:0:12}"
else
  build_needed=false
  reason="upstream main unchanged since ${last_version:-the last build} (${last_commit:0:12})"
fi

if [[ "$PRINT_METADATA" -eq 1 ]]; then
  cat <<EOF
build_needed=${build_needed}
head_commit=${HEAD_COMMIT}
last_commit=${last_commit}
last_version=${last_version}
reason=${reason}
EOF
else
  printf '%s\n' "$build_needed"
fi

if [[ "$build_needed" == false ]]; then
  echo "nightly: nothing to do — $reason" >&2
fi
