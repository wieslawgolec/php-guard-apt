#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://wieslawgolec.github.io/php-guard-apt"
KEY_URL="${REPO_URL}/KEY.gpg"
KEYRING="/usr/share/keyrings/php-guard.gpg"
LIST_FILE="/etc/apt/sources.list.d/php-guard.list"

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

# --- Download and install the key ---
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading key: $KEY_URL"
curl -fsSL "$KEY_URL" -o "$tmp/KEY.gpg"

mkdir -p /usr/share/keyrings
# dearmor if the file is ASCII-armored; otherwise install as-is
if gpg --dearmor < "$tmp/KEY.gpg" > "$tmp/keyring.gpg" 2>/dev/null; then
  install -m 0644 "$tmp/keyring.gpg" "$KEYRING"
else
  install -m 0644 "$tmp/KEY.gpg" "$KEYRING"
fi
echo "Installed keyring: $KEYRING"

# --- Write the sources entry (single bracket block, space-separated options) ---
echo "Writing $LIST_FILE"
cat > "$LIST_FILE" <<EOF
deb [signed-by=${KEYRING} arch=${ARCH}] ${REPO_URL} ${SUITE} main
EOF
chmod 0644 "$LIST_FILE"

# --- Refresh package lists ---
echo "Running apt update..."
apt-get update

echo "Done. php-guard-apt is configured for suite '$SUITE' (${ARCH})."
