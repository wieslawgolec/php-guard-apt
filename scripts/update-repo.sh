#!/usr/bin/env bash
set -euo pipefail

SUITE="${1:?usage: update-repo.sh <suite>}"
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
  dpkg-scansources "pool/${SUITE}/main" /dev/null > "$SRC/Sources"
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
