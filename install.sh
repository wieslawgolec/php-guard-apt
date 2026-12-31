#!/usr/bin/env bash
#
# install.sh — configure the php-guard APT repository on Ubuntu.
#
# Usage:
#   sudo bash install.sh              # stable releases only (default)
#   sudo bash install.sh --unstable   # stable releases + daily builds
#   (scripts/add-php-guard-repo.sh is the same script under another name)
#
#   curl -fsSL https://wieslawgolec.github.io/php-guard-apt/install.sh | sudo bash
#   curl -fsSL https://wieslawgolec.github.io/php-guard-apt/install.sh | sudo bash -s -- --unstable
#
# --unstable adds the <codename>-unstable suite in a second sources file. Its
# packages are NotAutomatic: nothing from it is installed until you ask for a
# daily build explicitly (see the README, "Daily builds (unstable)").
#
set -euo pipefail

REPO_URL="https://wieslawgolec.github.io/php-guard-apt"
KEY_URL="${REPO_URL}/KEY.gpg"
KEYRING="/etc/apt/keyrings/php-guard.gpg"
LIST_FILE="/etc/apt/sources.list.d/php-guard.list"
UNSTABLE_LIST_FILE="/etc/apt/sources.list.d/php-guard-unstable.list"
EXPECTED_FINGERPRINT="83A9447CFD128D8AC1782BEB02C16DC0E54DFF6C"

WITH_UNSTABLE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --unstable) WITH_UNSTABLE=1; shift ;;
    -h|--help)
      sed -n '/^# Usage:/,/^#$/p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) echo "Unknown argument: $1 (supported: --unstable)" >&2; exit 2 ;;
  esac
done

if [[ $EUID -ne 0 ]]; then
  echo "Please run as root: sudo $0" >&2
  exit 1
fi

# --- Detect suite (codename) ---
. /etc/os-release
SUITE="${VERSION_CODENAME:-}"
if [[ -z "$SUITE" && -n "${VERSION_ID:-}" ]]; then
  case "$VERSION_ID" in
    20.04) SUITE="focal" ;;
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
case "$SUITE" in
  focal|jammy|noble|resolute) ;;
  *)
    echo "Ubuntu '$SUITE' is not supported by this repository (focal, jammy, noble, resolute)." >&2
    exit 1 ;;
esac
echo "Detected suite: $SUITE"
if [[ "$SUITE" == "focal" ]]; then
  # Ubuntu 20.04 has reached end of standard support, so the focal packages
  # are a best-effort backport: say so, but do not stop the installation.
  echo "WARNING: Ubuntu 20.04 (focal) is end-of-life." >&2
  echo "         Packages for focal are a best-effort backport, not guaranteed," >&2
  echo "         and may be discontinued at any time (see README, \"Supported releases\")." >&2
fi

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
install -d -m 0755 /etc/apt/keyrings
if gpg --dearmor < "$tmp/KEY.gpg" > "$tmp/keyring.gpg" 2>/dev/null; then
  install -m 0644 "$tmp/keyring.gpg" "$KEYRING"
else
  install -m 0644 "$tmp/KEY.gpg" "$KEYRING"
fi
echo "Installed keyring: $KEYRING"

# --- Write the sources entries ---
echo "Writing $LIST_FILE"
cat > "$LIST_FILE" <<EOF
deb [signed-by=${KEYRING} arch=${ARCH}] ${REPO_URL} ${SUITE} main
EOF
chmod 0644 "$LIST_FILE"

if [[ "$WITH_UNSTABLE" -eq 1 ]]; then
  echo "Writing $UNSTABLE_LIST_FILE"
  cat > "$UNSTABLE_LIST_FILE" <<EOF
deb [signed-by=${KEYRING} arch=${ARCH}] ${REPO_URL} ${SUITE}-unstable main
EOF
  chmod 0644 "$UNSTABLE_LIST_FILE"
fi

# --- Refresh package lists ---
echo "Running apt update..."
apt-get update

echo "Done. php-guard-apt is configured for suite '$SUITE' (${ARCH})."
echo "Install with: apt-get install php8.6-guard   # or the version matching your PHP"
if [[ "$WITH_UNSTABLE" -eq 1 ]]; then
  echo "Daily builds (opt-in, nothing is installed from them automatically):"
  echo "  apt-get install -t ${SUITE}-unstable php8.6-guard"
fi
