# php-guard-apt

APT repository hosting `.deb` packages for [php-guard](https://github.com/wieslawgolec/php-guard).

Packages are published automatically whenever a new `php-guard` release is tagged. The repository is served as a static site from GitHub Pages and signed with a GPG key so `apt` can verify package integrity.

- **Repository URL:** https://wieslawgolec.github.io/php-guard-apt
- **Signing key:** https://wieslawgolec.github.io/php-guard-apt/KEY.gpg
- **Package name:** `php-guard`

## Supported Ubuntu releases

| Ubuntu | Codename   |
|--------|------------|
| 22.04  | `jammy`    |
| 24.04  | `noble`    |
| 26.04  | `resolute` |

## Installation

### Quick install (one-liner)

Run this on Ubuntu 22.04, 24.04, or 26.04. It detects your release codename and architecture, imports the signing key, adds the repository, and refreshes the package list.

```bash
sudo bash -c '
set -e
REPO_URL="https://wieslawgolec.github.io/php-guard-apt"
KEYRING="/usr/share/keyrings/php-guard.gpg"
LIST="/etc/apt/sources.list.d/php-guard.list"

. /etc/os-release
SUITE="${VERSION_CODENAME}"
ARCH="$(dpkg --print-architecture)"

mkdir -p /usr/share/keyrings
curl -fsSL "${REPO_URL}/KEY.gpg" | gpg --dearmor -o "${KEYRING}"
chmod 0644 "${KEYRING}"

echo "deb [signed-by=${KEYRING} arch=${ARCH}] ${REPO_URL} ${SUITE} main" > "${LIST}"

apt-get update
'
```
Then install the package:

```bash
sudo apt-get install php-guard
```
### Manual install (step by step)
```bash
# 1. Import the signing key
sudo mkdir -p /usr/share/keyrings
curl -fsSL https://wieslawgolec.github.io/php-guard-apt/KEY.gpg \
  | sudo gpg --dearmor -o /usr/share/keyrings/php-guard.gpg
sudo chmod 0644 /usr/share/keyrings/php-guard.gpg

# 2. Add the repository (replace 'noble' with your release codename)
echo "deb [signed-by=/usr/share/keyrings/php-guard.gpg arch=amd64] https://wieslawgolec.github.io/php-guard-apt noble main" \
  | sudo tee /etc/apt/sources.list.d/php-guard.list > /dev/null

# 3. Refresh package lists
sudo apt-get update
```

Replace noble with `jammy` (22.04), `noble` (24.04), or `resolute` (26.04). If you're not sure of your codename:

```bash
. /etc/os-release && echo "$VERSION_CODENAME"
```
### Verification

Confirm the repository is configured and the package is visible:

```bash
apt-cache policy php-guard
```
Expected output includes a `Candidate` version and the repository URL in the version table:

```text
php-guard:
  Installed: (none)
  Candidate: 0.0.1
  Version table:
     0.0.1 500
        500 https://wieslawgolec.github.io/php-guard-apt noble/main amd64 Packages
```
To simulate an install without making changes:

```bash
sudo apt-get install --simulate php-guard
```

## Support the project

If this plugin saves you time, you can support development:

- **GitHub Sponsors:** [github.com/sponsors/wieslawgolec](https://github.com/sponsors/wieslawgolec)
- **Buy Me a Coffee:** [buymeacoffee.com/wieslawgolec](https://buymeacoffee.com/wieslawgolec)

## License

This project is licensed under the **MIT License**.  
See the [LICENSE](LICENSE) file for the full text.