#!/usr/bin/env bash
#
# scripts/generate-docs.sh
#
# Renders every release-tracked Markdown file from its template under
# docs/templates/. One awk pass per file; only {{UPPER_SNAKE}} tokens
# are substituted — all surrounding prose is preserved verbatim.
#
# Two kinds of publish share this repository and both regenerate the docs:
#
#  1. Release (php-guard-release dispatch). Inputs describe ONLY the release
#     that is being dispatched right now:
#       UPSTREAM_TAG        e.g. v0.0.2-alpha
#       UPSTREAM_COMMIT     e.g. 2e95ec1e775cb9db95f134551701e74d13d36187
#       UPSTREAM_BUILT_ON   e.g. 2026-12-28T06:56:33Z (release build timestamp)
#       SOURCE_DATE_EPOCH   Unix timestamp used for reproducible builds
#
#  2. Daily build (nightly workflow). Inputs describe the build being published:
#       NIGHTLY_VERSION     e.g. 0.0.4~git20261231.1   (see nightly-version.sh)
#       NIGHTLY_COMMIT      upstream main commit it was built from
#       NIGHTLY_BUILT_ON    ISO timestamp of the build
#     With these set, UPSTREAM_TAG & co. are optional: the stable tables keep
#     the metadata recorded in the committed PROVENANCE.md and BUILDING.md
#     (the stable release build instructions) is left untouched.
#
# Row data source: ./SHA256SUMS (refreshed earlier in the workflow). It lists
# the packages of ALL published releases and the current daily build.
#
# Per-release provenance: the tag / commit / build date of packages that are
# ALREADY in the pool is read from the committed PROVENANCE.md *before* it is
# re-rendered, so earlier releases keep their own metadata. Only rows whose
# upstream version matches UPSTREAM_TAG take their values from the env vars.
# A published version that is neither the dispatched release nor recorded in
# PROVENANCE.md is a hard error — provenance is never guessed. The same holds
# for daily builds: rows under pool/*-<POCKET>/ take their commit and build
# date from NIGHTLY_COMMIT / NIGHTLY_BUILT_ON or from the committed daily
# build table of PROVENANCE.md.
#
# Templates and the tokens they consume:
#   docs/templates/BUILDING.md.tmpl
#       scalars: {{UPSTREAM_TAG}} {{UPSTREAM_COMMIT}} {{UPSTREAM_VERSION}}
#                {{SOURCE_DATE_EPOCH}} {{SOURCE_DATE_EPOCH_ISO}} {{UPSTREAM_BUILT_ON}}
#   docs/templates/PROVENANCE.md.tmpl
#       block:   {{PACKAGE_ROWS}}        (7-column, deduped by content)
#       block:   {{NIGHTLY_ROWS}}        (5-column, deduped by content)
#   docs/templates/README.md.tmpl
#       block:   {{README_PACKAGE_ROWS}} (3-column, deduped + ubuntu collapsed)
#       block:   {{README_NIGHTLY_ROWS}} (3-column, deduped + ubuntu collapsed)
#
# Row collapsing rules:
#   PROVENANCE.md — one row per distinct (version, codename, arch, tag, commit, built_on).
#                   Duplicate PHP-variant builds of the same apt version collapse to one.
#   README.md     — one row per (base version, tag, commit). Ubuntu suffixes are
#                   collapsed position-wise into a pattern: a digit position that
#                   differs across entries becomes 'X'. E.g. 20.04/22.04/24.04/26.04
#                   → 2X.04, 22.04/32.04 → X2.04, 22.04/33.04 → XX.04.
#
# Row ordering rules (all four tables):
#   Primary key  : Ubuntu release, NEWEST first (26.04 → 20.04), so the top row
#                  is the newest package for the newest supported release.
#   Secondary key: apt version, NEWEST first (0.0.4 → 0.0.1; a daily build
#                  sorts below its released version). README rows collapse the
#                  Ubuntu suffixes, so their position is decided by the newest
#                  release in the group, then the version.
#   SHA256SUMS is walked in path order (focal first, oldest release first), so
#   the rows are sorted explicitly; input order does not matter.
#
# Any unsubstituted token left after rendering is a hard error.
#
set -euo pipefail
export LC_ALL=C

# --- required inputs ---------------------------------------------------------

# Suffix of the daily-build suites (pool/<codename>-<POCKET>/main).
POCKET="${NIGHTLY_POCKET:-unstable}"

RELEASE_MODE=0
NIGHTLY_MODE=0
if [[ -n "${NIGHTLY_VERSION:-}" ]]; then
  NIGHTLY_MODE=1
  : "${NIGHTLY_COMMIT:?NIGHTLY_VERSION is set, so NIGHTLY_COMMIT is required}"
  : "${NIGHTLY_BUILT_ON:?NIGHTLY_VERSION is set, so NIGHTLY_BUILT_ON is required}"
fi
if [[ -n "${UPSTREAM_TAG:-}" ]]; then
  RELEASE_MODE=1
  : "${UPSTREAM_COMMIT:?UPSTREAM_TAG is set, so UPSTREAM_COMMIT is required}"
  : "${SOURCE_DATE_EPOCH:?UPSTREAM_TAG is set, so SOURCE_DATE_EPOCH is required}"
  : "${UPSTREAM_BUILT_ON:?UPSTREAM_TAG is set, so UPSTREAM_BUILT_ON is required}"
fi
if [[ $RELEASE_MODE -eq 0 && $NIGHTLY_MODE -eq 0 ]]; then
  echo "ERROR: nothing to do: set the release inputs (UPSTREAM_TAG, UPSTREAM_COMMIT, SOURCE_DATE_EPOCH, UPSTREAM_BUILT_ON)" >&2
  echo "       or the daily-build inputs (NIGHTLY_VERSION, NIGHTLY_COMMIT, NIGHTLY_BUILT_ON)." >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Upstream version the dispatched tag refers to, reduced exactly the way
# tools/package.sh reduces it: strip a leading 'v', then drop everything
# from the first '-' (the pre-release suffix).
#   v0.0.2-alpha → 0.0.2      v1.2.3 → 1.2.3
UPSTREAM_VERSION=""
if [[ $RELEASE_MODE -eq 1 ]]; then
  UPSTREAM_VERSION="${UPSTREAM_TAG#v}"
  UPSTREAM_VERSION="${UPSTREAM_VERSION%%-*}"
  if ! [[ "$UPSTREAM_VERSION" =~ ^[0-9] ]]; then
    echo "ERROR: cannot derive an upstream version from UPSTREAM_TAG '$UPSTREAM_TAG' (got '$UPSTREAM_VERSION')" >&2
    exit 1
  fi
  if ! [[ "$SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]]; then
    echo "ERROR: SOURCE_DATE_EPOCH must be a Unix timestamp, got: $SOURCE_DATE_EPOCH" >&2
    exit 1
  fi
  export SOURCE_DATE_EPOCH_ISO="$(date -u -d "@${SOURCE_DATE_EPOCH}" +%FT%TZ 2>/dev/null || echo unknown)"
fi

export UPSTREAM_TAG="${UPSTREAM_TAG:-}" UPSTREAM_COMMIT="${UPSTREAM_COMMIT:-}" \
       SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-}" UPSTREAM_BUILT_ON="${UPSTREAM_BUILT_ON:-}" \
       UPSTREAM_VERSION="${UPSTREAM_VERSION:-}"

# --- helpers -----------------------------------------------------------------

codename() {
  case "$1" in
    *+ubuntu20.04) echo focal    ;;
    *+ubuntu22.04) echo jammy    ;;
    *+ubuntu24.04) echo noble    ;;
    *+ubuntu26.04) echo resolute ;;
    *)             echo unknown  ;;
  esac
}

# "0.0.1-1+ubuntu22.04"  →  "0.0.1-1|22.04"
# "0.0.1-1"             →  "0.0.1-1|"       (no ubuntu suffix)
split_version() {
  local ver="$1"
  if [[ "$ver" =~ ^(.+)\+ubuntu(.+)$ ]]; then
    printf '%s|%s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
  else
    printf '%s|\n' "$ver"
  fi
}

# Is this pool path a daily-build pool?  pool/jammy-unstable/main/... → yes
is_nightly_path() {
  [[ "$1" == pool/*-"$POCKET"/main/* ]]
}

# --- row ordering -------------------------------------------------------------
# Every table is sorted newest-first: newest supported Ubuntu release first,
# then the newest apt version first (see the header comment).

# "26.04" → "0026.0004" so that lexicographic order equals numeric order
# (also correct for future one- or three-digit majors like 9.10 / 128.04).
# An empty or unrecognized suffix gets the lowest key and sorts last.
ubuntu_sort_key() {
  local num="${1:-}"
  if [[ "$num" =~ ^([0-9]+)\.([0-9]+)$ ]]; then
    printf '%04d.%04d\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
  else
    printf '0000.0000\n'
  fi
}

# Sort a rows file in place (one "| apt-version | … |" row per line):
# primary key Ubuntu release descending, secondary key apt version descending.
sort_apt_rows() {
  local f="$1" tmp
  tmp="$(mktemp)"
  awk -F'|' '{
    ver = $2
    gsub(/^[ \t]+/, "", ver); gsub(/[ \t]+$/, "", ver)
    ubuntu = "0000.0000"
    i = index(ver, "+ubuntu")
    if (i > 0) {
      num = substr(ver, i + 7)          # length("+ubuntu") == 7
      if (num ~ /^[0-9]+\.[0-9]+$/) {
        split(num, a, ".")
        ubuntu = sprintf("%04d.%04d", a[1], a[2])
      }
    }
    base = ver; sub(/\+ubuntu.*$/, "", base)
    printf "%s\t%s\t%s\n", ubuntu, base, $0
  }' "$f" \
    | sort -t "$(printf '\t')" -k1,1r -k2,2Vr \
    | cut -f3- > "$tmp"
  mv "$tmp" "$f"
}

# Given a list of ubuntu numbers, e.g. "22.04" "24.04" "26.04", return a
# pattern where each digit position that differs becomes 'X', e.g. "2X.04".
# Non-digit characters (the dot) are preserved.
pattern_ubuntu() {
  local first="${1:?pattern_ubuntu needs at least one argument}"
  shift || true
  local result="$first"
  local len=${#first}
  local i ch all_same other
  for ((i = 0; i < len; i++)); do
    ch="${first:$i:1}"
    [[ "$ch" =~ [0-9] ]] || continue
    all_same=1
    for other in "$@"; do
      if [[ "${other:$i:1}" != "$ch" ]]; then
        all_same=0
        break
      fi
    done
    if [[ $all_same -eq 0 ]]; then
      result="${result:0:$i}X${result:$((i + 1))}"
    fi
  done
  printf '%s\n' "$result"
}

# --- provenance of earlier releases and of the current daily build -----------
#
# PROVENANCE.md is re-rendered by this script on every publish, but it is
# also the durable record of which upstream tag / commit / build date
# produced each published apt version. Read it BEFORE rendering so those
# values survive future regenerations instead of being overwritten with the
# metadata of whichever publish happens to run now.

declare -A prov_tag=()
declare -A prov_commit=()
declare -A prov_built_on=()
# Daily builds: apt version -> commit / build date (5-column table).
declare -A nprov_commit=()
declare -A nprov_built_on=()

if [[ -f PROVENANCE.md ]]; then
  # Stable table: | APT version | codename | arch | tag | commit | built on | script |
  prov_row_re='^\|([^|]+)\|([^|]+)\|([^|]+)\|([^|]+)\|([^|]+)\|([^|]+)\|([^|]+)\|$'
  # Daily-build table: | APT version | codename | commit | built on | script |
  nprov_row_re='^\|([^|]+)\|([^|]+)\|([^|]+)\|([^|]+)\|([^|]+)\|$'
  while IFS= read -r line; do
    if [[ "$line" =~ $prov_row_re ]]; then
      p_ver="${BASH_REMATCH[1]//[[:space:]]/}"
      p_tag="${BASH_REMATCH[4]//[[:space:]]/}"
      p_commit="${BASH_REMATCH[5]//[[:space:]]/}"
      p_built="${BASH_REMATCH[6]//[[:space:]]/}"
      # Data rows only: the apt version starts with a digit, the upstream
      # commit is a full sha1 and 'built on' is an ISO date. The table header
      # and separator rows are rejected by these checks.
      [[ "$p_ver"    =~ ^[0-9] ]]                        || continue
      [[ "$p_commit" =~ ^[0-9a-f]{40}$ ]]                 || continue
      [[ "$p_built"  =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ]]    || continue
      key="${p_ver%%+ubuntu*}"   # 0.0.1-1+ubuntu22.04 → 0.0.1-1
      prov_tag["$key"]="$p_tag"
      prov_commit["$key"]="$p_commit"
      prov_built_on["$key"]="$p_built"
    elif [[ "$line" =~ $nprov_row_re ]]; then
      p_ver="${BASH_REMATCH[1]//[[:space:]]/}"
      p_commit="${BASH_REMATCH[3]//[[:space:]]/}"
      p_built="${BASH_REMATCH[4]//[[:space:]]/}"
      [[ "$p_ver"    =~ ^[0-9] ]]                        || continue
      [[ "$p_commit" =~ ^[0-9a-f]{40}$ ]]                 || continue
      [[ "$p_built"  =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ]]    || continue
      nprov_commit["$p_ver"]="$p_commit"
      nprov_built_on["$p_ver"]="$p_built"
    fi
  done < PROVENANCE.md
fi

# --- build row tables from SHA256SUMS ----------------------------------------

rows_file="$(mktemp)"
readme_rows_file="$(mktemp)"
nightly_rows_file="$(mktemp)"
readme_nightly_rows_file="$(mktemp)"
trap 'rm -f "$rows_file" "$readme_rows_file" "$nightly_rows_file" "$readme_nightly_rows_file"' EXIT

declare -A seen_prov=()
declare -A seen_nightly=()
declare -A readme_groups=()
declare -a readme_group_order=()
declare -A readme_nightly_groups=()
declare -a readme_nightly_group_order=()

if [[ -f SHA256SUMS ]]; then
  while read -r _sha path; do
    path="${path#./}"
    case "$path" in *.deb) ;; *) continue ;; esac
    fname="$(basename "$path")"
    # php-guard_0.0.1-1+ubuntu22.04_amd64.deb
    # php-guard-8.1_0.0.1-1+ubuntu22.04_amd64.deb  → same ver/arch
    ver="${fname#*_}";  ver="${ver%%_*}"
    arch="${fname##*_}"; arch="${arch%.deb}"

    split_out="$(split_version "$ver")"
    IFS='|' read -r base_ver ubuntu_part <<< "$split_out"

    # ------------------------------------------------------------- daily build
    if is_nightly_path "$path"; then
      # Tag / commit / build date for THIS daily build:
      #   - the build being published right now (identified by its version),
      #   - or the build an earlier nightly run recorded in PROVENANCE.md,
      #   - or a hard error: never guess provenance.
      if [[ $NIGHTLY_MODE -eq 1 && "${base_ver%%-*}" == "$NIGHTLY_VERSION" ]]; then
        n_commit="$NIGHTLY_COMMIT"
        n_built_on="$NIGHTLY_BUILT_ON"
      elif [[ -n "${nprov_commit[$ver]:-}" ]]; then
        n_commit="${nprov_commit[$ver]}"
        n_built_on="${nprov_built_on[$ver]}"
      else
        echo "ERROR: no provenance metadata for the daily build '$ver' ($path)." >&2
        if [[ $NIGHTLY_MODE -eq 1 ]]; then
          echo "       It does not match NIGHTLY_VERSION '$NIGHTLY_VERSION': the unstable pool" >&2
          echo "       must be replaced completely on every nightly run (scripts/route-packages.sh --channel unstable)." >&2
        else
          echo "       PROVENANCE.md has no record for it. Re-run the nightly workflow," >&2
          echo "       or remove the stale files from pool/*-$POCKET/, before regenerating the docs." >&2
        fi
        exit 1
      fi

      # PROVENANCE: dedupe by full row content (the 13 PHP variants collapse).
      n_row="| ${ver} | $(codename "$ver") | ${n_commit} | ${n_built_on} | \`tools/package.sh\` |"
      if [[ -z "${seen_nightly[$n_row]:-}" ]]; then
        seen_nightly[$n_row]=1
        printf '%s\n' "$n_row" >> "$nightly_rows_file"
      fi

      # README: group by (base version, commit, build date); collect the
      # distinct ubuntu suffixes seen for the group.
      n_group_key="${base_ver}|${n_commit}|${n_built_on}"
      if [[ -z "${readme_nightly_groups[$n_group_key]+_}" ]]; then
        readme_nightly_group_order+=("$n_group_key")
        readme_nightly_groups[$n_group_key]="$ubuntu_part"
      else
        current="${readme_nightly_groups[$n_group_key]}"
        if [[ -z "$current" ]]; then
          readme_nightly_groups[$n_group_key]="$ubuntu_part"
        elif [[ -n "$ubuntu_part" && ";$current;" != *";$ubuntu_part;"* ]]; then
          readme_nightly_groups[$n_group_key]="${current};${ubuntu_part}"
        fi
      fi
      continue
    fi

    # ---------------------------------------------------------------- stable
    # Tag / commit / build date for THIS apt version:
    #   - the release being dispatched (identified by its upstream version),
    #   - or an earlier release, as recorded in the committed PROVENANCE.md,
    #   - or a hard error: never guess provenance.
    if [[ $RELEASE_MODE -eq 1 && "${base_ver%%-*}" == "$UPSTREAM_VERSION" ]]; then
      tag="$UPSTREAM_TAG"
      commit="$UPSTREAM_COMMIT"
      built_on="$UPSTREAM_BUILT_ON"
    elif [[ -n "${prov_tag[$base_ver]:-}" ]]; then
      tag="${prov_tag[$base_ver]}"
      commit="${prov_commit[$base_ver]}"
      built_on="${prov_built_on[$base_ver]}"
    else
      echo "ERROR: no provenance metadata for published APT version '$base_ver' ($path)." >&2
      echo "       It does not belong to the dispatched release (${UPSTREAM_TAG:-none} → ${UPSTREAM_VERSION:-none})" >&2
      echo "       and PROVENANCE.md has no record for it. Restore the PROVENANCE.md rows" >&2
      echo "       for that release, or re-run the workflow for that tag, before" >&2
      echo "       regenerating the docs." >&2
      exit 1
    fi

    # PROVENANCE: dedupe by full row content. The 13 PHP variants of the same
    # apt version produce the same row, so they collapse to one.
    prov_row="| ${ver} | $(codename "$ver") | ${arch} | ${tag} | ${commit} | ${built_on} | \`tools/package.sh\` |"
    if [[ -z "${seen_prov[$prov_row]:-}" ]]; then
      seen_prov[$prov_row]=1
      printf '%s\n' "$prov_row" >> "$rows_file"
    fi

    # README: group by (base version, tag, commit); collect each distinct
    # ubuntu suffix seen for that group.
    group_key="${base_ver}|${tag}|${commit}"

    if [[ -z "${readme_groups[$group_key]+_}" ]]; then
      # first time we see this group
      readme_group_order+=("$group_key")
      readme_groups[$group_key]="$ubuntu_part"
    else
      current="${readme_groups[$group_key]}"
      if [[ -z "$current" ]]; then
        readme_groups[$group_key]="$ubuntu_part"
      elif [[ -n "$ubuntu_part" && ";$current;" != *";$ubuntu_part;"* ]]; then
        readme_groups[$group_key]="${current};${ubuntu_part}"
      fi
    fi
  done < SHA256SUMS
fi

# Emit README rows — one per group, ubuntu suffix collapsed to a pattern,
# newest Ubuntu release first, then the newest version first.
emit_readme_rows() {
  # $1 = name of the associative array holding "ubuntu;suffixes" per group,
  # $2 = name of the indexed array with the group keys in first-seen order,
  # $3 = output file.
  local -n groups="$1" order="$2"
  local group_key base_ver a b ubuntu_parts non_empty p version_display pattern
  local keys_file sorted ubuntu_key best_key parts

  # Sort key per group: newest Ubuntu release in the group, then the apt
  # version. The group keys are then walked in sorted order.
  keys_file="$(mktemp)"
  for group_key in "${order[@]}"; do
    IFS='|' read -r base_ver a b <<< "$group_key"
    IFS=';' read -ra parts <<< "${groups[$group_key]}"
    best_key="0000.0000"
    for p in "${parts[@]}"; do
      [[ -n "$p" ]] || continue
      ubuntu_key="$(ubuntu_sort_key "$p")"
      if [[ "$ubuntu_key" > "$best_key" ]]; then best_key="$ubuntu_key"; fi
    done
    printf '%s\t%s\t%s\n' "$best_key" "$base_ver" "$group_key" >> "$keys_file"
  done

  sorted="$(mktemp)"
  sort -t "$(printf '\t')" -k1,1r -k2,2Vr "$keys_file" > "$sorted"

  while IFS=$'\t' read -r _key _ver group_key; do
    IFS='|' read -r base_ver a b <<< "$group_key"
    IFS=';' read -ra ubuntu_parts <<< "${groups[$group_key]}"

    non_empty=()
    for p in "${ubuntu_parts[@]}"; do
      [[ -n "$p" ]] && non_empty+=("$p")
    done

    if [[ ${#non_empty[@]} -eq 0 ]]; then
      version_display="$base_ver"
    elif [[ ${#non_empty[@]} -eq 1 ]]; then
      version_display="${base_ver}+ubuntu${non_empty[0]}"
    else
      pattern="$(pattern_ubuntu "${non_empty[@]}")"
      version_display="${base_ver}+ubuntu${pattern}"
    fi

    printf '| %s | %s | %s |\n' "$version_display" "$a" "$b" >> "$3"
  done < "$sorted"

  rm -f "$keys_file" "$sorted"
}

emit_readme_rows readme_groups readme_group_order "$readme_rows_file"
emit_readme_rows readme_nightly_groups readme_nightly_group_order "$readme_nightly_rows_file"

# Newest-first ordering of the per-suite tables (PROVENANCE.md).
sort_apt_rows "$rows_file"
sort_apt_rows "$nightly_rows_file"

export PACKAGE_ROWS_FILE="$rows_file"
export README_PACKAGE_ROWS_FILE="$readme_rows_file"
export NIGHTLY_ROWS_FILE="$nightly_rows_file"
export README_NIGHTLY_ROWS_FILE="$readme_nightly_rows_file"

# --- renderer ----------------------------------------------------------------

render() {
  local tpl="$1" out="$2"
  [[ -f "$tpl" ]] || { echo "ERROR: template not found: $tpl" >&2; return 1; }

  local tmp="${out}.tmp.$$"
  if ! awk '
    function esc(s) {
      gsub(/\\/, "\\\\\\\\", s)
      gsub(/&/,  "\\\\&",    s)
      return s
    }
    function load_file(f,    buf, line) {
      if (f == "") return ""
      buf = ""
      while ((getline line < f) > 0)
        buf = (buf == "" ? line : buf "\n" line)
      close(f)
      return buf
    }
    BEGIN {
      split("UPSTREAM_TAG UPSTREAM_COMMIT UPSTREAM_VERSION SOURCE_DATE_EPOCH SOURCE_DATE_EPOCH_ISO UPSTREAM_BUILT_ON", keys, " ")
      for (i in keys) val[keys[i]] = ENVIRON[keys[i]]
      val["PACKAGE_ROWS"]         = load_file(ENVIRON["PACKAGE_ROWS_FILE"])
      val["README_PACKAGE_ROWS"]  = load_file(ENVIRON["README_PACKAGE_ROWS_FILE"])
      val["NIGHTLY_ROWS"]         = load_file(ENVIRON["NIGHTLY_ROWS_FILE"])
      val["README_NIGHTLY_ROWS"]  = load_file(ENVIRON["README_NIGHTLY_ROWS_FILE"])
      for (k in val) val[k] = esc(val[k])
    }
    {
      line = $0
      for (k in val) gsub("\\{\\{" k "\\}\\}", val[k], line)
      if (match(line, /\{\{[A-Z0-9_]+\}\}/)) {
        printf("ERROR: unsubstituted token %s in %s\n",
               substr(line, RSTART, RLENGTH), FILENAME) > "/dev/stderr"
        exit 1
      }
      print line
    }
  ' "$tpl" > "$tmp"; then
    rm -f "$tmp"
    return 1
  fi

  mv "$tmp" "$out"
  echo "rendered $out from $tpl"
}

# --- template sanity ---------------------------------------------------------

require_placeholder() {
  local tpl="$1" token="$2"
  [[ -f "$tpl" ]] || { echo "ERROR: template not found: $tpl" >&2; exit 1; }
  grep -qF "$token" "$tpl" || {
    echo "ERROR: $tpl is missing placeholder $token" >&2
    exit 1
  }
}

require_placeholder docs/templates/BUILDING.md.tmpl   '{{UPSTREAM_COMMIT}}'
require_placeholder docs/templates/BUILDING.md.tmpl   '{{UPSTREAM_TAG}}'
require_placeholder docs/templates/BUILDING.md.tmpl   '{{UPSTREAM_VERSION}}'
require_placeholder docs/templates/BUILDING.md.tmpl   '{{SOURCE_DATE_EPOCH}}'
require_placeholder docs/templates/PROVENANCE.md.tmpl '{{PACKAGE_ROWS}}'
require_placeholder docs/templates/PROVENANCE.md.tmpl '{{NIGHTLY_ROWS}}'
require_placeholder docs/templates/README.md.tmpl     '{{README_PACKAGE_ROWS}}'
require_placeholder docs/templates/README.md.tmpl     '{{README_NIGHTLY_ROWS}}'

# --- render ------------------------------------------------------------------
# PROVENANCE.md and README.md always follow the pool. BUILDING.md describes
# the stable release build and is only re-rendered by a release publish.

render docs/templates/PROVENANCE.md.tmpl PROVENANCE.md
render docs/templates/README.md.tmpl     README.md
if [[ $RELEASE_MODE -eq 1 ]]; then
  render docs/templates/BUILDING.md.tmpl   BUILDING.md
  echo "all docs regenerated for ${UPSTREAM_TAG} (${UPSTREAM_COMMIT}) built on ${UPSTREAM_BUILT_ON}, SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH}"
else
  echo "docs regenerated for daily build ${NIGHTLY_VERSION} (${NIGHTLY_COMMIT}) built on ${NIGHTLY_BUILT_ON}; BUILDING.md left unchanged"
fi
