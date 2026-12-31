#!/usr/bin/env bash
#
# scripts/route-packages.sh
#
# Copies built package files (.deb, .dsc, .tar.gz) from an incoming directory
# into the per-suite pool directories of this repository.
#
# Usage:
#   route-packages.sh [--channel stable|unstable] [--pool-dir DIR] [--pocket NAME] <incoming-dir>
#
# Options:
#   --channel stable   (default) pool/<codename>/main — every published release
#                      is kept, as before
#   --channel unstable pool/<codename>-<pocket>/main — the daily builds. The
#                      previous daily build is REMOVED first, so the unstable
#                      suites only ever contain the latest build
#   --pool-dir DIR     pool directory to write to (default: ./pool of this repo)
#   --pocket NAME      suffix of the unstable suites (default: unstable)
#
# The suite is taken from the "+ubuntuXX.YY" suffix of each file name, the same
# convention tools/package.sh uses when it names the packages:
#   20.04 -> focal   22.04 -> jammy   24.04 -> noble   26.04 -> resolute
#   anything else -> ubuntu<XX.YY>
#
# NOTE on 20.04 (focal): Ubuntu 20.04 has reached end of standard support, so
# the focal packages are a best-effort backport that is not guaranteed and may
# be discontinued at any time (see the README, "Supported releases").
#
# Exit codes: 0 success, 1 no packages / inconsistent input, 2 usage error.
#
set -euo pipefail

CHANNEL="stable"
POOL_DIR=""
POCKET="unstable"

usage() { sed -n '/^# Usage:/,/^#$/p' "$0" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --channel)  CHANNEL="${2:?--channel needs a value}"; shift 2 ;;
    --pool-dir) POOL_DIR="${2:?--pool-dir needs a value}"; shift 2 ;;
    --pocket)   POCKET="${2:?--pocket needs a value}"; shift 2 ;;
    -h|--help)  usage; exit 0 ;;
    --*)        echo "ERROR: unknown option: $1" >&2; usage >&2; exit 2 ;;
    *)          break ;;
  esac
done

INCOMING="${1:-}"
[[ -n "$INCOMING" && -d "$INCOMING" ]] || { echo "ERROR: incoming directory not found: '${INCOMING:-}'" >&2; usage >&2; exit 2; }
[[ "$CHANNEL" == stable || "$CHANNEL" == unstable ]] || { echo "ERROR: --channel must be stable or unstable, got '$CHANNEL'" >&2; exit 2; }
[[ "$POCKET" =~ ^[a-z0-9]+$ ]] || { echo "ERROR: --pocket must be [a-z0-9]+, got '$POCKET'" >&2; exit 2; }

if [[ -z "$POOL_DIR" ]]; then
  SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
  POOL_DIR="$(CDPATH='' cd -- "$(dirname -- "$SCRIPT_PATH")/.." && pwd -P)/pool"
fi
mkdir -p "$POOL_DIR"

# --- unstable: remove the previous daily build --------------------------------
# Every pool/*-<pocket>/main directory is emptied, including suites that are
# not part of this build, so nothing older than today's build is ever served.
if [[ "$CHANNEL" == unstable ]]; then
  shopt -s nullglob
  for d in "$POOL_DIR"/*-"$POCKET"/main; do
    find "$d" -maxdepth 1 -type f \( -name '*.deb' -o -name '*.dsc' \
      -o -name '*.tar.gz' -o -name '*.tar.xz' \) -delete
    echo "  cleared $(basename "$(dirname "$d")"): previous daily build removed"
  done
  shopt -u nullglob
fi

# --- route --------------------------------------------------------------------
shopt -s nullglob
found=0
declare -A seen_versions=()
for f in "$INCOMING"/*.deb "$INCOMING"/*.dsc "$INCOMING"/*.tar.gz; do
  [[ -f "$f" ]] || continue
  found=1
  base="$(basename "$f")"
  # php8.6-guard_0.0.4~git20261231.1-1+ubuntu24.04_amd64.deb -> 24.04
  if [[ "$base" =~ \+ubuntu([0-9]+\.[0-9]+) ]]; then
    num="${BASH_REMATCH[1]}"
    case "$num" in
      20.04) suite=focal    ;;
      22.04) suite=jammy    ;;
      24.04) suite=noble    ;;
      26.04) suite=resolute ;;
      *)     suite="ubuntu${num}" ;;
    esac
  else
    if [[ "$CHANNEL" == unstable ]]; then
      echo "ERROR: $base has no +ubuntuXX.YY suffix; refusing to route it into the unstable channel." >&2
      exit 1
    fi
    echo "WARNING: $base has no +ubuntuXX.YY suffix; using suite 'generic'." >&2
    suite=generic
  fi

  if [[ "$CHANNEL" == unstable ]]; then
    # "0.0.4~git20261231.1-1+ubuntu24.04" -> "0.0.4~git20261231.1-1"
    ver="${base#*_}"; ver="${ver%%_*}"; ver="${ver%%+ubuntu*}"
    seen_versions["$ver"]=1
    target="$POOL_DIR/${suite}-${POCKET}/main"
  else
    target="$POOL_DIR/${suite}/main"
  fi

  mkdir -p "$target"
  cp -- "$f" "$target/$base"
  echo "  $base -> ${target#$POOL_DIR/}"
done
shopt -u nullglob

if [[ "$found" -eq 0 ]]; then
  echo "ERROR: no packages (.deb/.dsc/.tar.gz) found in $INCOMING." >&2
  exit 1
fi

# --- unstable: the whole set must be one build ---------------------------------
# A partially downloaded artifact or a build matrix that mixed two runs would
# otherwise publish two different versions as "the" daily build.
if [[ "$CHANNEL" == unstable ]]; then
  if [[ ${#seen_versions[@]} -ne 1 ]]; then
    echo "ERROR: the unstable channel must receive exactly one build, got ${#seen_versions[@]} versions:" >&2
    for v in "${!seen_versions[@]}"; do echo "         $v" >&2; done
    exit 1
  fi
  nightly_version="${!seen_versions[@]}"
  if ! [[ "$nightly_version" =~ ^[0-9][0-9A-Za-z.]*[~+]git[0-9]{8}\.[0-9]+-[0-9A-Za-z.]+$ ]]; then
    echo "ERROR: '$nightly_version' is not a daily-build version (<base>[~+]git<YYYYMMDD>.<build>-<rev>)." >&2
    echo "       Build with VERSION from scripts/nightly-version.sh." >&2
    exit 1
  fi
  # Every suite that received a binary must have received it for every package
  # of the set: .deb, .dsc and .tar.gz travel together.
  shopt -s nullglob
  for suite_dir in "$POOL_DIR"/*-"$POCKET"/main; do
    [[ -d "$suite_dir" ]] || continue
    debs=( "$suite_dir"/*.deb ); dscs=( "$suite_dir"/*.dsc ); tars=( "$suite_dir"/*.tar.gz )
    if [[ ${#debs[@]} -ne ${#dscs[@]} || ${#debs[@]} -ne ${#tars[@]} ]]; then
      echo "ERROR: incomplete build in ${suite_dir#$POOL_DIR/}: ${#debs[@]} .deb, ${#dscs[@]} .dsc, ${#tars[@]} .tar.gz" >&2
      exit 1
    fi
  done
  shopt -u nullglob
  echo "Daily build ${nightly_version%-*} (debian revision ${nightly_version##*-}) routed into the '*-$POCKET' suites."
fi
