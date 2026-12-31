#!/usr/bin/env bash
#
# scripts/update-repo.sh
#
# Regenerates and signs the APT indexes (Packages, Sources, Release) of ONE
# suite from its pool directory pool/<suite>/main.
#
# Usage:
#   update-repo.sh <suite> [--not-automatic]
#
#   <suite>           suite directory under dists/ and pool/ (e.g. noble, or
#                     noble-unstable for a daily-build suite)
#   --not-automatic   mark the suite "NotAutomatic: yes" / "ButAutomaticUpgrades:
#                     yes" in its Release file: apt never installs packages from
#                     it on its own (priority 1), but a package that was
#                     installed from it explicitly keeps receiving upgrades.
#                     Used for the daily-build suites so that adding such a
#                     suite to sources.list changes nothing until a daily build
#                     is installed by hand.
#
# GPG_PRIVATE_KEY (env) signs Release into Release.gpg and InRelease; without it
# the suite is left unsigned and a warning is printed.
#
set -euo pipefail

SUITE="${1:?usage: update-repo.sh <suite> [--not-automatic]}"
shift
NOT_AUTOMATIC=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --not-automatic) NOT_AUTOMATIC=1; shift ;;
    *) echo "update-repo.sh: unknown argument: $1" >&2; exit 2 ;;
  esac
done

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SUITE_DIR="$REPO_DIR/dists/${SUITE}"
BIN="$SUITE_DIR/main/binary-amd64"
SRC="$SUITE_DIR/main/source"

mkdir -p "$BIN" "$SRC"

# Run from the repo root so indexes emit relative Filenames
cd "$REPO_DIR"

# 1. Binary Packages index
dpkg-scanpackages --multiversion "pool/${SUITE}/main" /dev/null > "$BIN/Packages"
gzip -9c "$BIN/Packages" > "$BIN/Packages.gz"

# 2. Source packages index (if any .dsc exist)
if compgen -G "pool/${SUITE}/main/*.dsc" > /dev/null; then
  # dpkg-scansources SKIPS a .dsc whose checksum fields are malformed (e.g.
  # a sha256 digest in the `Files:` field, which must hold MD5), reports it
  # on stderr, exits 0 — and the Sources index would come out silently
  # empty ("apt-get source" broken, CI green).  Fail the run instead: any
  # stderr output or a non-zero exit is a broken source package.
  scan_err="$(mktemp)"
  scan_rc=0
  dpkg-scansources "pool/${SUITE}/main" /dev/null > "$SRC/Sources" 2> "$scan_err" || scan_rc=$?
  if [ "$scan_rc" -ne 0 ] || [ -s "$scan_err" ]; then
    cat "$scan_err" >&2
    rm -f "$scan_err"
    echo "ERROR: dpkg-scansources reported problems for pool/${SUITE}/main — Sources index not regenerated." >&2
    exit 1
  fi
  rm -f "$scan_err"
  if [ ! -s "$SRC/Sources" ]; then
    echo "ERROR: dpkg-scansources produced an empty Sources index although pool/${SUITE}/main contains .dsc files." >&2
    exit 1
  fi
  gzip -9c "$SRC/Sources" > "$SRC/Sources.gz"
else
  # Empty Sources so apt does not complain
  : > "$SRC/Sources"
  gzip -9c "$SRC/Sources" > "$SRC/Sources.gz"
fi

# 3. Release file
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin="php-guard" \
  -o APT::FTPArchive::Release::Label="php-guard" \
  -o APT::FTPArchive::Release::Suite="$SUITE" \
  -o APT::FTPArchive::Release::Codename="$SUITE" \
  -o APT::FTPArchive::Release::Architectures="amd64" \
  -o APT::FTPArchive::Release::Components="main" \
  release "$SUITE_DIR" > "$SUITE_DIR/Release"

# 3b. Daily-build suites are opt-in (see --not-automatic above). The two
# fields are inserted after the Suite header, before the checksum block.
if [ "$NOT_AUTOMATIC" -eq 1 ]; then
  if grep -q '^NotAutomatic:' "$SUITE_DIR/Release"; then
    sed -i 's/^NotAutomatic:.*/NotAutomatic: yes/; s/^ButAutomaticUpgrades:.*/ButAutomaticUpgrades: yes/' "$SUITE_DIR/Release"
  else
    awk '{ print }
          /^Suite:/ && !done { print "NotAutomatic: yes"; print "ButAutomaticUpgrades: yes"; done = 1 }' \
      "$SUITE_DIR/Release" > "$SUITE_DIR/Release.tmp"
    mv "$SUITE_DIR/Release.tmp" "$SUITE_DIR/Release"
  fi
  grep -q '^NotAutomatic: yes$' "$SUITE_DIR/Release" \
    || { echo "ERROR: failed to mark $SUITE as NotAutomatic" >&2; exit 1; }
fi

# 4. Sign
if [ -n "${GPG_PRIVATE_KEY:-}" ]; then
  echo "$GPG_PRIVATE_KEY" | gpg --batch --import
  KEY_ID=$(gpg --list-secret-keys --with-colons | awk -F: '/^sec/ {print $5; exit}')
  gpg --batch --yes --pinentry-mode loopback --passphrase '' \
      --armor --detach-sign --local-user "$KEY_ID" \
      -o "$SUITE_DIR/Release.gpg" "$SUITE_DIR/Release"
  gpg --batch --yes --pinentry-mode loopback --passphrase '' \
      --clearsign --local-user "$KEY_ID" \
      -o "$SUITE_DIR/InRelease" "$SUITE_DIR/Release"
else
  echo "GPG_PRIVATE_KEY not set; producing an unsigned repo" >&2
fi

echo "APT repository updated for suite $SUITE."
