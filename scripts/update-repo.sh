#!/usr/bin/env bash
set -euo pipefail

SUITE="${1:?usage: update-repo.sh <suite>}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SUITE_DIR="$REPO_DIR/dists/${SUITE}"
BIN="$SUITE_DIR/main/binary-amd64"

mkdir -p "$BIN"

# 1. Packages index (multiversion allows multiple versions of the same package)
# Run from the repo root so dpkg-scanpackages emits a relative Filename:
cd "$REPO_DIR"
dpkg-scanpackages --multiversion "pool/${SUITE}/main" /dev/null > "$BIN/Packages"
gzip -9c "$BIN/Packages" > "$BIN/Packages.gz"

# 2. Release file
# Suite Release goes at dists/<suite>/Release, NOT dists/<suite>/main/Release
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin="php-guard" \
  -o APT::FTPArchive::Release::Label="php-guard" \
  -o APT::FTPArchive::Release::Suite="$SUITE" \
  -o APT::FTPArchive::Release::Codename="$SUITE" \
  -o APT::FTPArchive::Release::Architectures="amd64" \
  -o APT::FTPArchive::Release::Components="main" \
  release "$SUITE_DIR" > "$SUITE_DIR/Release"

# 3. Sign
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

echo "APT repository updated."