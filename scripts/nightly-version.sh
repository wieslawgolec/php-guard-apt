#!/usr/bin/env bash
#
# scripts/nightly-version.sh
#
# Computes the APT version of the next daily ("unstable") build.
#
# Usage:
#   nightly-version.sh --upstream-version <GUARD_VERSION> [options]
#
# Options:
#   --upstream-version V   version string from guard.c (e.g. 0.0.4-alpha); the
#                          leading 'v' and everything from the first '-' are
#                          dropped, exactly like tools/package.sh does for a
#                          release (0.0.4-alpha -> 0.0.4)
#   --repo-root DIR        discover the pools below DIR (default: repository root)
#   --stable-pool DIR      one stable pool directory (repeatable; disables
#                          discovery for the stable channel)
#   --nightly-pool DIR     one nightly pool directory (repeatable)
#   --pocket NAME          suffix of the nightly suites (default: unstable)
#   --date YYYYMMDD        build date (default: today, UTC)
#   --print-metadata       print KEY=VALUE lines (for $GITHUB_OUTPUT) instead of
#                          only the version
#
# Version scheme
# --------------
# Daily builds are versioned after the upstream version they are built from,
# plus the build date and a build number:
#
#     <BASE>~git<YYYYMMDD>.<BUILD>      when BASE is newer than the last release
#     <BASE>+git<YYYYMMDD>.<BUILD>      when BASE was already released
#
# The two separators follow Debian version ordering so that a daily build is
# always installable next to, and never blocks, a stable release:
#
#   '~' sorts BEFORE the end of the version, so 0.0.4~git20261231.1 is
#       ABOVE the last release 0.0.3 and BELOW the upcoming release 0.0.4:
#       publishing 0.0.4 replaces the daily builds of 0.0.4.
#   '+' sorts AFTER the plain version, so 0.0.4+git20270105.1 is ABOVE the
#       already published 0.0.4 (upgrades from the release) and BELOW the next
#       release 0.0.5.
#
# BUILD is 1 for the first build of a day and increases when the nightly pools
# already contain a build with the same date (manual re-run of the workflow),
# so every build has a version strictly greater than the one it replaces.
#
# The result is passed to tools/package.sh as VERSION; it must not contain a
# '-' because package.sh cuts the version at the first hyphen.
#
set -euo pipefail

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
REPO_ROOT="$(CDPATH='' cd -- "$(dirname -- "$SCRIPT_PATH")/.." && pwd -P)"

UPSTREAM_VERSION=""
REPO_ROOT_ARG="$REPO_ROOT"
STABLE_POOLS=()
NIGHTLY_POOLS=()
POCKET="unstable"
DATE=""
PRINT_METADATA=0

usage() { sed -n '/^# Usage:/,/^#$/p' "$0" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --upstream-version) UPSTREAM_VERSION="${2:?--upstream-version needs a value}"; shift 2 ;;
    --repo-root)        REPO_ROOT_ARG="${2:?--repo-root needs a value}"; shift 2 ;;
    --stable-pool)      STABLE_POOLS+=("${2:?--stable-pool needs a value}"); shift 2 ;;
    --nightly-pool)     NIGHTLY_POOLS+=("${2:?--nightly-pool needs a value}"); shift 2 ;;
    --pocket)           POCKET="${2:?--pocket needs a value}"; shift 2 ;;
    --date)             DATE="${2:?--date needs a value}"; shift 2 ;;
    --print-metadata)   PRINT_METADATA=1; shift ;;
    -h|--help)          usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ -n "$UPSTREAM_VERSION" ]] || { echo "ERROR: --upstream-version is required" >&2; exit 2; }
[[ "$POCKET" =~ ^[a-z0-9]+$ ]] || { echo "ERROR: --pocket must be [a-z0-9]+, got '$POCKET'" >&2; exit 2; }
command -v dpkg >/dev/null 2>&1 || { echo "ERROR: dpkg is required (dpkg --compare-versions)" >&2; exit 1; }

if [[ -z "$DATE" ]]; then
  DATE="$(date -u +%Y%m%d)"
fi
[[ "$DATE" =~ ^[0-9]{8}$ ]] || { echo "ERROR: --date must be YYYYMMDD, got '$DATE'" >&2; exit 2; }

# --- pools -------------------------------------------------------------------
# Discovery: pool/<suite>/main. Suites ending in -<pocket> are nightly pools,
# everything else is stable.
if [[ ${#STABLE_POOLS[@]} -eq 0 && ${#NIGHTLY_POOLS[@]} -eq 0 && -d "$REPO_ROOT_ARG/pool" ]]; then
  shopt -s nullglob
  for d in "$REPO_ROOT_ARG"/pool/*/main; do
    suite="$(basename "$(dirname "$d")")"
    if [[ "$suite" == *-"$POCKET" ]]; then
      NIGHTLY_POOLS+=("$d")
    else
      STABLE_POOLS+=("$d")
    fi
  done
  shopt -u nullglob
fi

# "php8.6-guard_0.0.3-1+ubuntu24.04_amd64.deb" -> "0.0.3-1+ubuntu24.04"
apt_version_of_deb() {
  local v="${1#*_}"   # after the package name (first '_')
  v="${v%_*}"         # before the architecture suffix (last '_')
  printf '%s\n' "$v"
}

# --- BASE: upstream version, reduced like a release ---------------------------
BASE="${UPSTREAM_VERSION#v}"
BASE="${BASE%%-*}"
if ! [[ "$BASE" =~ ^[0-9][0-9A-Za-z.]*$ ]]; then
  echo "ERROR: cannot derive a base version from upstream version '$UPSTREAM_VERSION' (got '$BASE');" >&2
  echo "       expected something like 0.0.4-alpha or v1.2.3" >&2
  exit 1
fi

# --- latest stable release ----------------------------------------------------
STABLE_LATEST=""
shopt -s nullglob
for dir in "${STABLE_POOLS[@]}"; do
  for deb in "$dir"/*.deb; do
    v="$(apt_version_of_deb "$(basename "$deb")")"
    v="${v%%-*}"                       # drop the debian revision and +ubuntu suffix
    if [[ -z "$STABLE_LATEST" ]] || dpkg --compare-versions "$v" gt "$STABLE_LATEST"; then
      STABLE_LATEST="$v"
    fi
  done
done
shopt -u nullglob

if [[ -z "$STABLE_LATEST" ]]; then
  # No release has been published yet: every daily build is a pre-release.
  STABLE_LATEST="0"
  SCHEME="prerelease"
  SEP="~"
elif dpkg --compare-versions "$BASE" gt "$STABLE_LATEST"; then
  SCHEME="prerelease"
  SEP="~"
else
  SCHEME="snapshot"
  SEP="+"
fi

# --- build number: previous build of the same day + 1 -------------------------
# The nightly pools are replaced on every run, so at most one daily build is
# present; a build with today's date means the workflow was re-run today.
BUILD=1
shopt -s nullglob
for dir in "${NIGHTLY_POOLS[@]}"; do
  for deb in "$dir"/*.deb; do
    v="$(apt_version_of_deb "$(basename "$deb")")"
    if [[ "$v" =~ [~+]git${DATE}\.([0-9]+) ]]; then
      prev="${BASH_REMATCH[1]}"
      if (( prev >= BUILD )); then
        BUILD=$((prev + 1))
      fi
    fi
  done
done
shopt -u nullglob

NIGHTLY_VERSION="${BASE}${SEP}git${DATE}.${BUILD}"

if [[ "$PRINT_METADATA" -eq 1 ]]; then
  cat <<EOF
nightly_version=${NIGHTLY_VERSION}
nightly_base=${BASE}
nightly_date=${DATE}
nightly_build=${BUILD}
nightly_scheme=${SCHEME}
stable_latest=${STABLE_LATEST}
EOF
else
  printf '%s\n' "$NIGHTLY_VERSION"
fi
