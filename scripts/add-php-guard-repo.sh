#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://wieslawgolec.github.io/php-guard-apt"
KEY_URL="${REPO_URL}/KEY.gpg"
KEYRING="/etc/apt/keyrings/php-guard.gpg"
LIST_FILE="/etc/apt/sources.list.d/php-guard.list"
EXPECTED_FINGERPRINT="83A9447CFD128D8AC1782BEB02C16DC0E54DFF6C"

if [[ $EUID -ne 0 ]]; then
  echo "Please run as root: sudo $0" >&2
  exit 1
fi

# --- Detect suite (codename) ---
. /etc/os-release
SUITE="${VERSION_CODENAME:-}"
if [[ -z "$SUITE" && -n "${VERSION_ID:-}" ]]; then
  case "$VERSION_ID" in
    22.04) SUITE="jammy" ;;
    24.04) SUITE="noble" ;;
    26.04) SUITE="resolute" ;;
    *) echo "Unsupported Ubuntu version: $VERSION_ID" >&2; exit 1 ;;
  esac
fi
if [[ -z "$SUITE" ]]; then
  echo "Cannot determine Ubuntu suite (codename)." >&2
  exit 1
fi
echo "Detected suite: $SUITE"

ARCH="$(dpkg --print-architecture)"

# --- Ensure tools exist ---
if ! command -v curl >/dev/null 2>&1; then
  apt-get update && apt-get install -y curl
fi
if ! command -v gpg >/dev/null 2>&1; then
  apt-get update && apt-get install -y gnupg
fi

# --- Download and verify the key ---
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading key: $KEY_URL"
curl -fsSL "$KEY_URL" -o "$tmp/KEY.gpg"

# Verify fingerprint before installing
ACTUAL=$(gpg --with-colons --import-options show-only --import "$tmp/KEY.gpg" 2>/dev/null \
  | awk -F: '/^fpr:/ {print $10; exit}')

if [[ "$ACTUAL" != "$EXPECTED_FINGERPRINT" ]]; then
  echo "Fingerprint mismatch: expected $EXPECTED_FINGERPRINT, got $ACTUAL" >&2
  exit 1
fi
echo "Fingerprint verified: $ACTUAL"

# Install keyring
sudo install -d -m 0755 /etc/apt/keyrings
if gpg --dearmor < "$tmp/KEY.gpg" > "$tmp/keyring.gpg" 2>/dev/null; then
  install -m 0644 "$tmp/keyring.gpg" "$KEYRING"
else
  install -m 0644 "$tmp/KEY.gpg" "$KEYRING"
fi
echo "Installed keyring: $KEYRING"

# --- Write the sources entry ---
echo "Writing $LIST_FILE"
cat > "$LIST_FILE" <<EOF
deb [signed-by=${KEYRING} arch=${ARCH}] ${REPO_URL} ${SUITE} main
EOF
chmod 0644 "$LIST_FILE"

# --- Refresh package lists ---
echo "Running apt update..."
apt-get update

echo "Done. php-guard-apt is configured for suite '$SUITE' (${ARCH})."
echo "Install with: apt-get install php8.6-guard   # or the version matching your PHP"
