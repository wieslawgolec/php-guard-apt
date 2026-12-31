#!/usr/bin/env bash
#
# tests/run-tests.sh — self-contained tests for the repository scripts.
#
# Run from anywhere:  bash tests/run-tests.sh
#
# The tests copy scripts/, docs/templates/ and PROVENANCE.md into a temporary
# directory, build fixture pools from tiny real .deb files (dpkg-deb), and
# exercise nightly-version.sh, route-packages.sh, rebuild-indexes.sh /
# update-repo.sh and generate-docs.sh. apt-ftparchive is replaced by a stub
# when it is not installed; dpkg-deb and dpkg-scanpackages are required.
#
set -euo pipefail

SRC_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v dpkg-deb >/dev/null || { echo "dpkg-deb is required" >&2; exit 1; }
command -v dpkg-scanpackages >/dev/null || { echo "dpkg-scanpackages is required" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0
pass() { echo "PASS: $1"; passed=$((passed + 1)); }
fail() { echo "FAIL: $1"; failed=$((failed + 1)); }
check() { if "$@"; then pass "$MSG"; else fail "$MSG"; fi; }

# --- fixture helpers -----------------------------------------------------------

# make_deb <output-file> <package> <version>
make_deb() {
  local out="$1" pkg="$2" ver="$3" dir
  dir="$(mktemp -d "$WORK/deb.XXXXXX")"
  mkdir -p "$dir/DEBIAN"
  cat > "$dir/DEBIAN/control" <<EOF
Package: $pkg
Version: $ver
Section: php
Priority: optional
Architecture: amd64
Maintainer: Test <test@example.invalid>
Depends: ${pkg#php}-common
Provides: php-guard
Description: test package $pkg $ver
 fixture
EOF
  dpkg-deb --build --root-owner-group "$dir" "$out" >/dev/null
  rm -rf "$dir"
}

# make_src <dir> <base> : a minimal, parseable source package
# (<base>.tar.gz + <base>.dsc), named like tools/package.sh names them.
# The `Files:` field carries an MD5 digest (the format dpkg-scansources
# requires); the sha256 goes into `Checksums-Sha256:` — exactly what a
# fixed tools/package.sh emits.  (A fixture that put sha256 into `Files:`
# once masked a bug where dpkg-scansources silently dropped every source
# entry and the published Sources index came out empty.)
make_src() {
  local dir="$1" base="$2"
  mkdir -p "$dir"
  echo "source" > "$dir/${base}.tar.gz"
  cat > "$dir/${base}.dsc" <<EOF
Format: 3.0 (native)
Source: ${base%%_*}
Binary: ${base%%_*}
Architecture: any
Version: ${base#*_}
Maintainer: Test <test@example.invalid>
Files:
 $(md5sum "$dir/${base}.tar.gz" | cut -d' ' -f1) $(stat -c%s "$dir/${base}.tar.gz") ${base}.tar.gz
Checksums-Sha256:
 $(sha256sum "$dir/${base}.tar.gz" | cut -d' ' -f1) $(stat -c%s "$dir/${base}.tar.gz") ${base}.tar.gz
EOF
}

# make_set <directory> <apt-version-without-ubuntu> : one .deb/.dsc/.tar.gz
# per suite for php8.6-guard, named the way tools/package.sh names them.
make_set() {
  local dir="$1" ver="$2" num base
  mkdir -p "$dir"
  for num in 20.04 22.04 24.04 26.04; do
    base="php8.6-guard_${ver}-1+ubuntu${num}"
    make_deb "$dir/${base}_amd64.deb" php8.6-guard "${ver}-1+ubuntu${num}"
    make_src "$dir" "$base"
  done
}

# new_repo <name> : fresh copy of the repository scripts + templates
new_repo() {
  local r="$WORK/$1" num suite base
  mkdir -p "$r/scripts" "$r/docs"
  cp "$SRC_ROOT"/scripts/*.sh "$r/scripts/"
  cp -r "$SRC_ROOT/docs/templates" "$r/docs/"
  cp "$SRC_ROOT/PROVENANCE.md" "$SRC_ROOT/BUILDING.md" "$r/"
  echo "not-a-key" > "$r/KEY.gpg"
  mkdir -p "$r/pool/jammy/main" "$r/pool/noble/main" "$r/pool/resolute/main"
  # one stable release (0.0.3) in every suite, as published today
  for num in 22.04 24.04 26.04; do
    case "$num" in 22.04) suite=jammy ;; 24.04) suite=noble ;; 26.04) suite=resolute ;; esac
    base="php8.6-guard_0.0.3-1+ubuntu${num}"
    make_deb "$r/pool/$suite/main/${base}_amd64.deb" php8.6-guard "0.0.3-1+ubuntu${num}"
    make_src "$r/pool/$suite/main" "$base"
  done
  (cd "$r" && bash scripts/gen-checksums.sh >/dev/null)
  echo "$r"
}

# stable rows of PROVENANCE.md use the real 0.0.3 release record, so the
# fixture pools must publish exactly that version.
grep -q '0.0.3-1+ubuntu24.04 | noble' "$SRC_ROOT/PROVENANCE.md" \
  || { echo "fixture expects PROVENANCE.md to record the 0.0.3 release" >&2; exit 1; }

# ===========================================================================
echo "=== nightly-version.sh ==="
# ===========================================================================
R="$(new_repo nv)"

MSG="unreleased upstream version becomes a pre-release (~) above the stable release"
check test "$(bash scripts/nightly-version.sh --repo-root "$R" --upstream-version 0.0.4-alpha --date 20261231)" = "0.0.4~git20261231.1"
MSG="a leading 'v' and any pre-release suffix are stripped like package.sh does"
check test "$(bash scripts/nightly-version.sh --repo-root "$R" --upstream-version v0.0.5-beta --date 20261231)" = "0.0.5~git20261231.1"
MSG="already released upstream version becomes a snapshot (+) that still upgrades from the release"
check test "$(bash scripts/nightly-version.sh --repo-root "$R" --upstream-version 0.0.3-alpha --date 20261231)" = "0.0.3+git20261231.1"
MSG="an upstream version older than the latest release is a snapshot too"
check test "$(bash scripts/nightly-version.sh --repo-root "$R" --upstream-version 0.0.2-alpha --date 20261231)" = "0.0.2+git20261231.1"
MSG="daily-build version sorts above the last release and below the upcoming release"
check bash -c "dpkg --compare-versions 0.0.3 lt 0.0.4~git20261231.1 && dpkg --compare-versions 0.0.4~git20261231.1 lt 0.0.4"
MSG="snapshot version sorts above its release and below the next release"
check bash -c "dpkg --compare-versions 0.0.3 lt 0.0.3+git20261231.1 && dpkg --compare-versions 0.0.3+git20261231.1 lt 0.0.4"

mkdir -p "$R/pool/noble-unstable/main"
make_deb "$R/pool/noble-unstable/main/php8.6-guard_0.0.4~git20261231.1-1+ubuntu24.04_amd64.deb" php8.6-guard "0.0.4~git20261231.1-1+ubuntu24.04"
MSG="a build of the same day already in the pool bumps the build number"
check test "$(bash scripts/nightly-version.sh --repo-root "$R" --upstream-version 0.0.4-alpha --date 20261231)" = "0.0.4~git20261231.2"
MSG="a build from an earlier day does not bump the build number"
check test "$(bash scripts/nightly-version.sh --repo-root "$R" --upstream-version 0.0.4-alpha --date 20270101)" = "0.0.4~git20270101.1"
MSG="explicit --stable-pool / --nightly-pool directories are honoured"
check test "$(bash scripts/nightly-version.sh --upstream-version 0.0.4-alpha --date 20261231 --stable-pool "$R/pool/noble/main" --nightly-pool "$R/pool/noble-unstable/main")" = "0.0.4~git20261231.2"
MSG="without any release published every daily build is a pre-release"
check test "$(bash scripts/nightly-version.sh --upstream-version 0.0.1-alpha --date 20261231 --stable-pool "$WORK/does-not-exist")" = "0.0.1~git20261231.1"
MSG="--print-metadata emits GITHUB_OUTPUT-style lines"
check bash -c "bash scripts/nightly-version.sh --repo-root '$R' --upstream-version 0.0.4-alpha --date 20261231 --print-metadata | grep -qx 'nightly_scheme=prerelease'"
MSG="an upstream version without a numeric base is rejected"
check bash -c "! bash scripts/nightly-version.sh --repo-root '$R' --upstream-version alpha --date 20261231 2>/dev/null"
MSG="a malformed date is rejected"
check bash -c "! bash scripts/nightly-version.sh --repo-root '$R' --upstream-version 0.0.4-alpha --date 2026-12-31 2>/dev/null"

# ===========================================================================
echo "=== nightly-state.sh / nightly-changed.sh ==="
# ===========================================================================
R="$(new_repo state)"
SHA_A=1111111111111111111111111111111111111111
SHA_B=2222222222222222222222222222222222222222

MSG="show on a fresh repository reports no build"
check bash -c "test \"\$(bash scripts/nightly-state.sh show --repo-root '$R' | sort -u | tr '\n' ' ')\" = 'nightly_last_build= nightly_last_commit= nightly_last_date= nightly_last_version= '"
MSG="update writes the state and show reads it back"
check bash -c "bash scripts/nightly-state.sh update --repo-root '$R' --commit $SHA_A --version 0.0.4~git20261231.1 --date 20261231 --build 1 >/dev/null && bash scripts/nightly-state.sh show --repo-root '$R' | grep -qx 'nightly_last_commit=$SHA_A' && bash scripts/nightly-state.sh show --repo-root '$R' | grep -qx 'nightly_last_version=0.0.4~git20261231.1'"
MSG="the state file is valid shell (sourceable) and leaves no temp file behind"
check bash -c "bash -n '$R/nightly-state.env' && grep -qx 'NIGHTLY_LAST_COMMIT=$SHA_A' '$R/nightly-state.env' && ! ls '$R'/nightly-state.env.tmp.* >/dev/null 2>&1"
MSG="update rejects a short commit sha"
check bash -c "! bash scripts/nightly-state.sh update --repo-root '$R' --commit abc123 --version 0.0.4~git20261231.1 --date 20261231 --build 1 >/dev/null 2>&1"
MSG="update rejects a release version (no git date/build)"
check bash -c "! bash scripts/nightly-state.sh update --repo-root '$R' --commit $SHA_A --version 0.0.4-1 --date 20261231 --build 1 >/dev/null 2>&1"
MSG="update rejects a malformed date"
check bash -c "! bash scripts/nightly-state.sh update --repo-root '$R' --commit $SHA_A --version 0.0.4~git20261231.1 --date 2026-12-31 --build 1 >/dev/null 2>&1"

R2="$(new_repo state-fresh)"   # no nightly-state.env yet
MSG="no state recorded yet -> build"
check bash -c "bash scripts/nightly-changed.sh --repo-root '$R2' --head-commit $SHA_A --print-metadata | grep -qx 'build_needed=true' && bash scripts/nightly-changed.sh --repo-root '$R2' --head-commit $SHA_A --print-metadata | grep -qx 'reason=no daily build recorded yet'"
bash scripts/nightly-state.sh update --repo-root "$R" --commit "$SHA_A" --version 0.0.4~git20261231.1 --date 20261231 --build 1 >/dev/null
INCOMING="$WORK/incoming-state"; make_set "$INCOMING" "0.0.4~git20261231.1"
(cd "$R" && bash scripts/route-packages.sh --channel unstable "$INCOMING" >/dev/null)
MSG="same upstream commit and packages present -> no build (this is the 'no daily commit' case)"
check bash -c "bash scripts/nightly-changed.sh --repo-root '$R' --head-commit $SHA_A | grep -q '^false$'"
MSG="different upstream commit -> build"
check bash -c "bash scripts/nightly-changed.sh --repo-root '$R' --head-commit $SHA_B --print-metadata | grep -qx 'reason=upstream changed: 111111111111 -> 222222222222'"
MSG="--force builds even when nothing changed"
check bash -c "bash scripts/nightly-changed.sh --repo-root '$R' --head-commit $SHA_A --force --print-metadata | grep -qx 'build_needed=true'"
MSG="state present but the unstable pools are empty -> build (self-heal)"
check bash -c "mv '$R'/pool/*-unstable/main/*.deb '$WORK/' && bash scripts/nightly-changed.sh --repo-root '$R' --head-commit $SHA_A --print-metadata | grep -qx 'build_needed=true' && mv '$WORK'/*.deb '$R/pool/noble-unstable/main/'"
MSG="a malformed head commit is rejected"
check bash -c "! bash scripts/nightly-changed.sh --repo-root '$R' --head-commit not-a-sha 2>/dev/null"

# ===========================================================================
echo "=== route-packages.sh ==="
# ===========================================================================
R="$(new_repo rp)"
INCOMING="$WORK/incoming-stable"
make_set "$INCOMING" 0.0.4
(cd "$R" && bash scripts/route-packages.sh --channel stable "$INCOMING" >/dev/null)
MSG="stable channel routes by +ubuntu suffix into pool/<codename>/main"
check test -f "$R/pool/focal/main/php8.6-guard_0.0.4-1+ubuntu20.04_amd64.deb" -a -f "$R/pool/jammy/main/php8.6-guard_0.0.4-1+ubuntu22.04_amd64.deb" -a -f "$R/pool/noble/main/php8.6-guard_0.0.4-1+ubuntu24.04_amd64.deb" -a -f "$R/pool/resolute/main/php8.6-guard_0.0.4-1+ubuntu26.04_amd64.deb"
MSG="stable channel keeps the earlier release"
check test -f "$R/pool/jammy/main/php8.6-guard_0.0.3-1+ubuntu22.04_amd64.deb"

INCOMING="$WORK/incoming-day1"
make_set "$INCOMING" "0.0.4~git20261231.1"
(cd "$R" && bash scripts/route-packages.sh --channel unstable "$INCOMING" >/dev/null)
MSG="unstable channel routes into pool/<codename>-unstable/main"
check test -f "$R/pool/focal-unstable/main/php8.6-guard_0.0.4~git20261231.1-1+ubuntu20.04_amd64.deb" -a -f "$R/pool/jammy-unstable/main/php8.6-guard_0.0.4~git20261231.1-1+ubuntu22.04_amd64.deb" -a -f "$R/pool/noble-unstable/main/php8.6-guard_0.0.4~git20261231.1-1+ubuntu24.04_amd64.deb"
MSG="unstable channel leaves the stable pool untouched"
check test -f "$R/pool/jammy/main/php8.6-guard_0.0.3-1+ubuntu22.04_amd64.deb" -a ! -e "$R/pool/jammy/main/php8.6-guard_0.0.4~git20261231.1-1+ubuntu22.04_amd64.deb"

INCOMING="$WORK/incoming-day2"
make_set "$INCOMING" "0.0.4~git20270101.1"
(cd "$R" && bash scripts/route-packages.sh --channel unstable "$INCOMING" >/dev/null)
MSG="a new daily build replaces the previous one (only one build remains)"
check bash -c "[ \$(ls '$R'/pool/*-unstable/main/*.deb | wc -l) -eq 4 ] && ! ls '$R'/pool/*-unstable/main/*20261231* >/dev/null 2>&1 && ls '$R'/pool/*-unstable/main/*20270101*.deb >/dev/null 2>&1"

INCOMING="$WORK/incoming-mixed"
make_set "$INCOMING" "0.0.4~git20270102.1"
make_deb "$INCOMING/php8.5-guard_0.0.4~git20270102.2-1+ubuntu24.04_amd64.deb" php8.5-guard "0.0.4~git20270102.2-1+ubuntu24.04"
MSG="two different builds in one incoming set are rejected"
check bash -c "!(cd '$R' && bash scripts/route-packages.sh --channel unstable '$INCOMING' >/dev/null 2>&1)"

INCOMING="$WORK/incoming-release"
make_set "$INCOMING" 0.0.5
MSG="a release version (no git date/build) is rejected in the unstable channel"
check bash -c "!(cd '$R' && bash scripts/route-packages.sh --channel unstable '$INCOMING' >/dev/null 2>&1)"
MSG="an empty incoming directory is an error"
check bash -c "mkdir -p '$WORK/empty' && !(cd '$R' && bash scripts/route-packages.sh --channel stable '$WORK/empty' >/dev/null 2>&1)"

# ===========================================================================
echo "=== rebuild-indexes.sh / update-repo.sh ==="
# ===========================================================================
# apt-ftparchive writes the Release file; stub it when it is not installed.
if ! command -v apt-ftparchive >/dev/null 2>&1; then
  mkdir -p "$WORK/bin"
  cat > "$WORK/bin/apt-ftparchive" <<'EOF'
#!/usr/bin/env bash
# Minimal stand-in for "apt-ftparchive -o K=V ... release <dir>": prints a
# Release header naming the suite, like the real one does.
dir=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o)       shift 2 ;;
    release)  shift ;;
    *)        dir="$1"; shift ;;
  esac
done
echo "Architectures: amd64"
echo "Codename: $(basename "$dir")"
echo "Components: main"
echo "Date: Thu, 31 Dec 2026 02:00:00 UTC"
echo "Label: php-guard"
echo "Origin: php-guard"
echo "Suite: $(basename "$dir")"
EOF
  chmod +x "$WORK/bin/apt-ftparchive"
  export PATH="$WORK/bin:$PATH"
  echo "(apt-ftparchive not installed: using a stub for the Release header)"
fi
R="$(new_repo idx)"
INCOMING="$WORK/incoming-idx"
make_set "$INCOMING" "0.0.4~git20261231.1"
(cd "$R" && bash scripts/route-packages.sh --channel unstable "$INCOMING" >/dev/null)
(cd "$R" && bash scripts/rebuild-indexes.sh >/dev/null 2>&1) || true
MSG="indexes are generated for the stable and the unstable suites"
check test -s "$R/dists/focal-unstable/main/binary-amd64/Packages" -a -s "$R/dists/noble/main/binary-amd64/Packages" -a -s "$R/dists/noble-unstable/main/binary-amd64/Packages"
MSG="the nightly suite lists the daily build, the stable suite does not"
check bash -c "grep -q 'Version: 0.0.4~git20261231.1-1+ubuntu24.04' '$R/dists/noble-unstable/main/binary-amd64/Packages' && ! grep -q 'git2026' '$R/dists/noble/main/binary-amd64/Packages'"
MSG="the nightly suite is marked NotAutomatic / ButAutomaticUpgrades"
check bash -c "grep -qx 'NotAutomatic: yes' '$R/dists/noble-unstable/Release' && grep -qx 'ButAutomaticUpgrades: yes' '$R/dists/noble-unstable/Release'"
MSG="the stable suite is not marked NotAutomatic"
check bash -c "! grep -q '^NotAutomatic:' '$R/dists/noble/Release'"

MSG="the Sources index lists the source package (MD5 Files + Checksums-Sha256)"
check bash -c "grep -q '^Package: php8.6-guard$' '$R/dists/noble-unstable/main/source/Sources' && grep -A1 '^Files:' '$R/dists/noble-unstable/main/source/Sources' | grep -Eq ' [0-9a-f]{32} ' && grep -q '^Checksums-Sha256:' '$R/dists/noble-unstable/main/source/Sources'"

MSG="gen-checksums.sh writes MD5SUMS covering the same files as SHA256SUMS"
check bash -c "cd '$R' && bash scripts/gen-checksums.sh >/dev/null && test -s MD5SUMS && test \"\$(cut -d' ' -f3- MD5SUMS | sort)\" = \"\$(cut -d' ' -f3- SHA256SUMS | sort)\" && md5sum -c --quiet MD5SUMS"

# Regression guard: a .dsc carrying a sha256 digest in its `Files:` field
# (the form published before the fix) makes dpkg-scansources skip the
# entry, print to stderr and exit 0 — which used to produce a silently
# empty Sources index with CI green.  update-repo.sh must fail loudly.
BADBASE="php8.6-guard_0.0.4~git20261231.1-1+ubuntu24.04"
BADPOOL="$R/pool/noble-unstable/main"
cat > "$BADPOOL/$BADBASE.dsc" <<EOF
Format: 3.0 (native)
Source: php8.6-guard
Binary: php8.6-guard
Architecture: any
Version: 0.0.4~git20261231.1-1+ubuntu24.04
Maintainer: Test <test@example.invalid>
Files:
 $(sha256sum "$BADPOOL/$BADBASE.tar.gz" | cut -d' ' -f1) $(stat -c%s "$BADPOOL/$BADBASE.tar.gz") $BADBASE.tar.gz
EOF
MSG="a .dsc with sha256 in the Files field makes update-repo.sh fail loudly"
check bash -c "!(cd '$R' && bash scripts/update-repo.sh noble-unstable >/dev/null 2>&1)"

# ===========================================================================
echo "=== generate-docs.sh ==="
# ===========================================================================
R="$(new_repo docs)"
INCOMING="$WORK/incoming-docs"
make_set "$INCOMING" "0.0.4~git20261231.1"
(cd "$R" && bash scripts/route-packages.sh --channel unstable "$INCOMING" >/dev/null)
(cd "$R" && bash scripts/gen-checksums.sh >/dev/null)
cp "$R/BUILDING.md" "$WORK/BUILDING.before"

MSG="nightly mode renders README/PROVENANCE and leaves BUILDING.md alone"
check bash -c "cd '$R' && NIGHTLY_VERSION=0.0.4~git20261231.1 NIGHTLY_COMMIT=9c53975d433aecd3d51ed1d30d51536763ab3f87 NIGHTLY_BUILT_ON=2026-12-31T02:00:00Z bash scripts/generate-docs.sh >/dev/null && cmp -s BUILDING.md '$WORK/BUILDING.before'"
MSG="PROVENANCE.md lists the daily build per suite"
check bash -c "grep -q '^| 0.0.4~git20261231.1-1+ubuntu20.04 | focal | 9c53975d433aecd3d51ed1d30d51536763ab3f87 | 2026-12-31T02:00:00Z' '$R/PROVENANCE.md' && grep -q '^| 0.0.4~git20261231.1-1+ubuntu24.04 | noble | 9c53975d433aecd3d51ed1d30d51536763ab3f87 | 2026-12-31T02:00:00Z' '$R/PROVENANCE.md'"
MSG="README collapses the daily build into one row with a 2X.04 pattern (20.04/22.04/24.04/26.04)"
check bash -c "grep -q '^| 0.0.4~git20261231.1-1+ubuntu2X.04 | 9c53975d433aecd3d51ed1d30d51536763ab3f87 | 2026-12-31T02:00:00Z |' '$R/README.md'"
MSG="stable rows keep their recorded provenance in nightly mode"
check bash -c "grep -q '^| 0.0.3-1+ubuntu24.04 | noble | amd64 | v0.0.3-alpha | 02090d81eff6c6902f1140bf734526ac5f6e6630 |' '$R/PROVENANCE.md'"

MSG="daily-build rows are sorted newest Ubuntu release first (resolute above focal)"
check bash -c "cd '$R' && test \"\$(grep -m1 '^| 0\\.0\\.4~git' PROVENANCE.md | cut -d'|' -f2)\" = ' 0.0.4~git20261231.1-1+ubuntu26.04 ' && test \"\$(grep '^| 0\\.0\\.4~git' PROVENANCE.md | tail -1 | cut -d'|' -f2)\" = ' 0.0.4~git20261231.1-1+ubuntu20.04 '"

make_set "$WORK/incoming-rel" 0.0.4
(cd "$R" && bash scripts/route-packages.sh --channel stable "$WORK/incoming-rel" >/dev/null)
(cd "$R" && bash scripts/gen-checksums.sh >/dev/null)
MSG="release mode records the dispatched release and keeps the committed daily build"
check bash -c "cd '$R' && UPSTREAM_TAG=v0.0.4-alpha UPSTREAM_COMMIT=1111111111111111111111111111111111111111 UPSTREAM_BUILT_ON=2027-01-10T00:00:00Z SOURCE_DATE_EPOCH=1790000000 bash scripts/generate-docs.sh >/dev/null && grep -q '^| 0.0.4-1+ubuntu20.04 | focal | amd64 | v0.0.4-alpha | 1111111111111111111111111111111111111111 |' PROVENANCE.md && grep -q '^| 0.0.4-1+ubuntu24.04 | noble | amd64 | v0.0.4-alpha | 1111111111111111111111111111111111111111 |' PROVENANCE.md && grep -q '^| 0.0.4~git20261231.1-1+ubuntu24.04 | noble | 9c53975d433aecd3d51ed1d30d51536763ab3f87 |' PROVENANCE.md"
MSG="README collapses the release into one row with a 2X.04 pattern across all four suites"
check bash -c "grep -q '^| 0.0.4-1+ubuntu2X.04 | v0.0.4-alpha | 1111111111111111111111111111111111111111 |' '$R/README.md'"
MSG="BUILDING.md is re-rendered in release mode"
check bash -c "grep -q 'v0.0.4-alpha' '$R/BUILDING.md' && grep -q '1111111111111111111111111111111111111111' '$R/BUILDING.md'"

MSG="stable rows are sorted newest release first, newest version first, focal last"
check bash -c "cd '$R' && test \"\$(grep -m1 '^| 0\\.0\\.4-1' PROVENANCE.md | cut -d'|' -f2)\" = ' 0.0.4-1+ubuntu26.04 ' && test \"\$(grep -m1 '^| 0\\.0\\.3-' PROVENANCE.md | cut -d'|' -f2)\" = ' 0.0.3-1+ubuntu26.04 ' && test \"\$(grep '^| 0\\.0\\.4-1' PROVENANCE.md | tail -1 | cut -d'|' -f2)\" = ' 0.0.4-1+ubuntu20.04 '"
MSG="README provenance rows are sorted newest version first (0.0.4 above 0.0.3)"
check bash -c "cd '$R' && test \"\$(grep -m1 '^| 0\\.0\\.4-1' README.md | cut -d'|' -f2)\" = ' 0.0.4-1+ubuntu2X.04 ' && test \"\$(grep -m1 '^| 0\\.0\\.3-' README.md | cut -d'|' -f2)\" = ' 0.0.3-1+ubuntu2X.04 '"

cp "$SRC_ROOT/PROVENANCE.md" "$R/PROVENANCE.md"   # no daily-build record
(cd "$R" && rm -f pool/focal/main/*0.0.4-1* pool/noble/main/*0.0.4-1* pool/jammy/main/*0.0.4-1* pool/resolute/main/*0.0.4-1* && bash scripts/gen-checksums.sh >/dev/null)
MSG="a daily build without provenance (not dispatched, not recorded) is a hard error"
check bash -c "!(cd '$R' && NIGHTLY_VERSION=0.0.4~git20261231.9 NIGHTLY_COMMIT=9c53975d433aecd3d51ed1d30d51536763ab3f87 NIGHTLY_BUILT_ON=2026-12-31T09:00:00Z bash scripts/generate-docs.sh >/dev/null 2>&1)"
MSG="running without any input is an error"
check bash -c "!(cd '$R' && bash scripts/generate-docs.sh >/dev/null 2>&1)"

# ===========================================================================
echo "=== install.sh ==="
# ===========================================================================
MSG="install.sh --help documents --unstable"
check bash -c "bash '$SRC_ROOT/install.sh' --help | grep -q -- '--unstable'"
MSG="install.sh rejects unknown options"
check bash -c "! bash '$SRC_ROOT/install.sh' --bogus >/dev/null 2>&1"
MSG="install.sh accepts Ubuntu 20.04 (focal) and warns it is a best-effort backport"
check bash -c "grep -q '20.04) SUITE=\"focal\"' '$SRC_ROOT/install.sh' && grep -q 'focal|jammy|noble|resolute' '$SRC_ROOT/install.sh' && grep -q 'best-effort backport' '$SRC_ROOT/install.sh'"
MSG="scripts/add-php-guard-repo.sh stays identical to install.sh"
check cmp -s "$SRC_ROOT/install.sh" "$SRC_ROOT/scripts/add-php-guard-repo.sh"

echo
echo "=== Summary ==="
echo "Passed: $passed"
echo "Failed: $failed"
[ "$failed" -eq 0 ]
