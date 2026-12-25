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
#   UPSTREAM_COMMIT     e.g. c1d455d754240017af568b682e557ccb92662605
#   SOURCE_DATE_EPOCH   Unix timestamp used for reproducible builds
#
# Row data source: ./SHA256SUMS (refreshed earlier in the workflow).
#
# Templates and the tokens they consume:
#   docs/templates/BUILDING.md.tmpl
#       scalars: {{UPSTREAM_TAG}} {{UPSTREAM_COMMIT}}
#                {{SOURCE_DATE_EPOCH}} {{SOURCE_DATE_EPOCH_ISO}} {{UPSTREAM_BUILT_ON}}
#   docs/templates/PROVENANCE.md.tmpl
#       scalar + block: {{PACKAGE_ROWS}}        (7-column table)
#   docs/templates/README.md.tmpl
#       scalar + block: {{README_PACKAGE_ROWS}} (3-column table)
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

# --- codename mapping --------------------------------------------------------

codename() {
  case "$1" in
    *+ubuntu22.04) echo jammy    ;;
    *+ubuntu24.04) echo noble    ;;
    *+ubuntu26.04) echo resolute ;;
    *)             echo unknown  ;;
  esac
}

# --- build row tables from SHA256SUMS ---------------------------------------

rows_file="$(mktemp)"
readme_rows_file="$(mktemp)"
trap 'rm -f "$rows_file" "$readme_rows_file"' EXIT

if [[ -f SHA256SUMS ]]; then
  while read -r _sha path; do
    path="${path#./}"
    case "$path" in *.deb) ;; *) continue ;; esac
    fname="$(basename "$path")"
    # php-guard_0.0.1-1+ubuntu22.04_amd64.deb
    ver="${fname#*_}";  ver="${ver%%_*}"
    arch="${fname##*_}"; arch="${arch%.deb}"

    # PROVENANCE.md — 7 columns
    printf '| %s | %s | %s | %s | %s | %s | `tools/package.sh` |\n' \
      "$ver" "$(codename "$ver")" "$arch" \
      "$UPSTREAM_TAG" "$UPSTREAM_COMMIT" "$UPSTREAM_BUILT_ON" \
      >> "$rows_file"

    # README.md — 3 columns
    printf '| %s | %s | %s |\n' \
      "$ver" "$UPSTREAM_TAG" "$UPSTREAM_COMMIT" \
      >> "$readme_rows_file"
  done < SHA256SUMS
fi

export PACKAGE_ROWS_FILE="$rows_file"
export README_PACKAGE_ROWS_FILE="$readme_rows_file"

# --- renderer ----------------------------------------------------------------

# One awk pass per file:
#   1. scalars are read from env
#   2. block tokens (rows files) are read as newline-joined strings
#   3. replacement values are escaped for gsub (& and \)
#   4. every {{UPPER_SNAKE}} token is substituted
#   5. an unsubstituted token is a hard error
render() {
  local tpl="$1" out="$2"

  [[ -f "$tpl" ]] || { echo "ERROR: template not found: $tpl" >&2; return 1; }

  local tmp="${out}.tmp.$$"
  if ! awk '
    # Escape a string so it is safe as a gsub replacement:
    #   \  ->  \\
    #   &  ->  \&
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
      for (k in val) {
        gsub("\\{\\{" k "\\}\\}", val[k], line)
      }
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

# --- template sanity: catch typos before rendering --------------------------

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
require_placeholder docs/templates/BUILDING.md.tmpl   '{{UPSTREAM_BUILT_ON}}'
require_placeholder docs/templates/PROVENANCE.md.tmpl '{{PACKAGE_ROWS}}'
require_placeholder docs/templates/README.md.tmpl     '{{README_PACKAGE_ROWS}}'

# --- render all three --------------------------------------------------------

render docs/templates/BUILDING.md.tmpl   BUILDING.md
render docs/templates/PROVENANCE.md.tmpl PROVENANCE.md
render docs/templates/README.md.tmpl     README.md

echo "all docs regenerated for ${UPSTREAM_TAG} (${UPSTREAM_COMMIT}) built on ${UPSTREAM_BUILT_ON}, SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH}"