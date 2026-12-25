#!/usr/bin/env bash
#
# tools/generate-docs.sh
#
# Renders every release-tracked Markdown file from its template under
# docs/templates/. One awk pass per file; only {{UPPER_SNAKE}} tokens
# are substituted — all surrounding prose is preserved verbatim.
#
# Inputs (env vars, normally from the php-guard-release dispatch payload):
#   UPSTREAM_TAG        e.g. v0.0.1-alpha
#   UPSTREAM_COMMIT     e.g. 47108b27f9bdaedd0c1a63fa9c49805555c46657
#   SOURCE_DATE_EPOCH   Unix timestamp used for reproducible builds
#
# Row data source: ./SHA256SUMS (refreshed earlier in the workflow).
#
# Templates and the tokens they consume:
#   docs/templates/BUILDING.md.tmpl
#       scalars: {{UPSTREAM_TAG}} {{UPSTREAM_COMMIT}}
#                {{SOURCE_DATE_EPOCH}} {{SOURCE_DATE_EPOCH_ISO}} {{UPSTREAM_BUILT_ON}}
#   docs/templates/PROVENANCE.md.tmpl
#       scalar + block: {{PACKAGE_ROWS}}        (7-column, deduped by content)
#   docs/templates/README.md.tmpl
#       scalar + block: {{README_PACKAGE_ROWS}} (3-column, deduped + ubuntu collapsed)
#
# Row collapsing rules:
#   PROVENANCE.md — one row per distinct (version, codename, arch, tag, commit, built_on).
#                   Duplicate PHP-variant builds of the same apt version collapse to one.
#   README.md     — one row per (base version, tag, commit). Ubuntu suffixes are
#                   collapsed position-wise into a pattern: a digit position that
#                   differs across entries becomes 'X'. E.g. 22.04/24.04/26.04 → 2X.04,
#                   22.04/32.04 → X2.04, 22.04/33.04 → XX.04.
#
# Any unsubstituted token left after rendering is a hard error.
#
set -euo pipefail

# --- required inputs ---------------------------------------------------------

: "${UPSTREAM_TAG:?UPSTREAM_TAG env var is required}"
: "${UPSTREAM_COMMIT:?UPSTREAM_COMMIT env var is required}"
: "${SOURCE_DATE_EPOCH:?SOURCE_DATE_EPOCH env var is required}"
: "${UPSTREAM_BUILT_ON:?missing UPSTREAM_BUILT_ON}"

if ! [[ "$SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]]; then
  echo "ERROR: SOURCE_DATE_EPOCH must be a Unix timestamp, got: $SOURCE_DATE_EPOCH" >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

export UPSTREAM_TAG UPSTREAM_COMMIT SOURCE_DATE_EPOCH UPSTREAM_BUILT_ON
export SOURCE_DATE_EPOCH_ISO="$(date -u -d "@${SOURCE_DATE_EPOCH}" +%FT%TZ 2>/dev/null || echo unknown)"

# --- helpers -----------------------------------------------------------------

codename() {
  case "$1" in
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

# --- build row tables from SHA256SUMS ----------------------------------------

rows_file="$(mktemp)"
readme_rows_file="$(mktemp)"
trap 'rm -f "$rows_file" "$readme_rows_file"' EXIT

declare -A seen_prov=()
declare -A readme_groups=()
declare -a readme_group_order=()

if [[ -f SHA256SUMS ]]; then
  while read -r _sha path; do
    path="${path#./}"
    case "$path" in *.deb) ;; *) continue ;; esac
    fname="$(basename "$path")"
    # php-guard_0.0.1-1+ubuntu22.04_amd64.deb
    # php-guard-8.1_0.0.1-1+ubuntu22.04_amd64.deb  → same ver/arch
    ver="${fname#*_}";  ver="${ver%%_*}"
    arch="${fname##*_}"; arch="${arch%.deb}"

    # PROVENANCE: dedupe by full row content. The 13 PHP variants of the same
    # apt version produce the same row, so they collapse to one.
    prov_row="| ${ver} | $(codename "$ver") | ${arch} | ${UPSTREAM_TAG} | ${UPSTREAM_COMMIT} | ${UPSTREAM_BUILT_ON} | \`tools/package.sh\` |"
    if [[ -z "${seen_prov[$prov_row]:-}" ]]; then
      seen_prov[$prov_row]=1
      printf '%s\n' "$prov_row" >> "$rows_file"
    fi

    # README: group by (base version, tag, commit); collect each distinct
    # ubuntu suffix seen for that group.
    split_out="$(split_version "$ver")"
    IFS='|' read -r base_ver ubuntu_part <<< "$split_out"
    group_key="${base_ver}|${UPSTREAM_TAG}|${UPSTREAM_COMMIT}"

    if [[ -z "${readme_groups[$group_key]+_}" ]]; then
      # first time we see this group
      readme_group_order+=("$group_key")
      readme_groups[$group_key]="$ubuntu_part"
    else
      current="${readme_groups[$group_key]}"
      if [[ -z "$current" ]]; then
        readme_groups[$group_key]="$ubuntu_part"
      elif [[ ";$current;" != *";$ubuntu_part;"* ]]; then
        readme_groups[$group_key]="${current};${ubuntu_part}"
      fi
    fi
  done < SHA256SUMS
fi

# Emit README rows — one per group, ubuntu suffix collapsed to a pattern.
for group_key in "${readme_group_order[@]}"; do
  IFS='|' read -r base_ver tag commit <<< "$group_key"
  IFS=';' read -ra ubuntu_parts <<< "${readme_groups[$group_key]}"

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

  printf '| %s | %s | %s |\n' "$version_display" "$tag" "$commit" >> "$readme_rows_file"
done

export PACKAGE_ROWS_FILE="$rows_file"
export README_PACKAGE_ROWS_FILE="$readme_rows_file"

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
      split("UPSTREAM_TAG UPSTREAM_COMMIT SOURCE_DATE_EPOCH SOURCE_DATE_EPOCH_ISO UPSTREAM_BUILT_ON", keys, " ")
      for (i in keys) val[keys[i]] = ENVIRON[keys[i]]
      val["PACKAGE_ROWS"]        = load_file(ENVIRON["PACKAGE_ROWS_FILE"])
      val["README_PACKAGE_ROWS"] = load_file(ENVIRON["README_PACKAGE_ROWS_FILE"])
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
require_placeholder docs/templates/BUILDING.md.tmpl   '{{SOURCE_DATE_EPOCH}}'
require_placeholder docs/templates/PROVENANCE.md.tmpl '{{PACKAGE_ROWS}}'
require_placeholder docs/templates/README.md.tmpl     '{{README_PACKAGE_ROWS}}'

# --- render all three --------------------------------------------------------

render docs/templates/BUILDING.md.tmpl   BUILDING.md
render docs/templates/PROVENANCE.md.tmpl PROVENANCE.md
render docs/templates/README.md.tmpl     README.md

echo "all docs regenerated for ${UPSTREAM_TAG} (${UPSTREAM_COMMIT}) built on ${UPSTREAM_BUILT_ON}, SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH}"