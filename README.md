# php-guard APT repository

Signed APT repository for [`php-guard`](https://github.com/wieslawgolec/php-guard),
served from GitHub Pages.

## Table of contents

- [What is php-guard](#what-is-php-guard)
- [Supported releases](#supported-releases)
- [Installation](#installation)
- [Verifying the signing key](#verifying-the-signing-key)
- [Verifying a downloaded package](#verifying-a-downloaded-package)
- [Package provenance](#package-provenance)
- [Building from source](#building-from-source)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [Contributing](#contributing)

## What is php-guard

php-guard is a PHP extension that hooks a set of dangerous functions (`exec`, `system`, `shell_exec`, `passthru`, `proc_open`, `popen`, `pcntl_exec`, `putenv`, `dl`, `assert`) and `eval()`, logs every call, and can optionally block them according to configurable POSIX Extended Regular Expression rules. It supports PHP 7.0 through 8.7 (including current git master). Runtime requirements are a matching `phpX.Y-common` package for the target PHP version; the extension is packaged as `phpX.Y-guard` (which provides the virtual package `php-guard`).

- Upstream project: https://github.com/wieslawgolec/php-guard
- Packaged by: Wieslaw Golec <wieslawgolec@crazysales.com.au>
- License: MIT

## Supported releases

| Ubuntu release | Codename  | Architecture | Status     |
|----------------|-----------|--------------|------------|
| 24.04          | noble     | amd64        | supported  |
| 22.04          | jammy     | amd64        | supported  |
| 26.04          | resolute  | amd64        | supported  |

Releases are dropped when upstream `php-guard` stops supporting them or when
the Ubuntu release reaches end of standard support. Removals are announced in
[CHANGELOG.md](CHANGELOG.md).

## Installation

### Recommended: manual steps with key verification

```bash
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://wieslawgolec.github.io/php-guard-apt/KEY.gpg \
  | sudo gpg --dearmor -o /etc/apt/keyrings/php-guard.gpg
```

Check the fingerprint before continuing:

```bash
gpg --show-keys --with-fingerprint /etc/apt/keyrings/php-guard.gpg
```

Expected fingerprint:

```
83A9447CFD128D8AC1782BEB02C16DC0E54DFF6C
```

Then add the repository (replace `noble` with your release codename: `jammy`, `noble`, or `resolute`):

```bash
echo "deb [signed-by=/etc/apt/keyrings/php-guard.gpg] \
https://wieslawgolec.github.io/php-guard-apt noble main" \
  | sudo tee /etc/apt/sources.list.d/php-guard.list
sudo apt-get update
sudo apt-get install php8.6-guard   # or the phpX.Y-guard matching your PHP version
```

> The instructions above use `signed-by=` with a dedicated keyring, which is
> the recommended approach on current Ubuntu releases. Do not use `apt-key`,
> which is deprecated.

### Convenience: one-liner

```bash
curl -fsSL https://wieslawgolec.github.io/php-guard-apt/install.sh | sudo bash
```

The one-liner fetches the key, verifies its fingerprint against the expected value, and adds the repository. Use the manual steps above if you want to inspect the key interactively first.

### Verify the package is available

```bash
apt-cache policy php8.6-guard
# or
apt-cache policy php-guard
```

## Verifying the signing key

The repository is signed with the key whose fingerprint is
`83A9447CFD128D8AC1782BEB02C16DC0E54DFF6C`. To confirm the key on an already-configured system:

```bash
gpg --show-keys --with-fingerprint /etc/apt/keyrings/php-guard.gpg
```

For an out-of-band check, compare the fingerprint against a source you trust
(for example the upstream project's release announcement) rather than against
this README alone.

- Key ID: `02C16DC0E54DFF6C`
- Key expiration: none (does not expire)
- Rotation procedure: see [SECURITY.md](SECURITY.md).

## Verifying a downloaded package

`apt` verifies repository metadata automatically. For an additional check on a
`.deb` file downloaded directly:

```bash
# Compare against the published checksums
curl -fsSLO https://wieslawgolec.github.io/php-guard-apt/SHA256SUMS
sha256sum -c SHA256SUMS --ignore-missing
```

Optional: verify the package signature itself with `debsig-verify`. This
requires a debsig policy in `/etc/debsig/policies/02C16DC0E54DFF6C/`. See
`man debsig-verify` for the policy format.

## Package provenance

Each published package corresponds to a specific upstream commit:

| APT package version          | Upstream tag     | Built from                          |
|------------------------------|------------------|-------------------------------------|
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu22.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu24.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |
| 0.0.1-1+ubuntu26.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |

Source packages are published alongside binaries so `apt-get source php8.6-guard` (or `php-guard`) works. See [PROVENANCE.md](PROVENANCE.md) for the full mapping and build inputs.

## Building from source

See [BUILDING.md](BUILDING.md).

## Troubleshooting

- `apt-get update` fails with `NO_PUBKEY` — the keyring is missing or the
  `signed-by=` path is wrong. Re-run the key install step and confirm the
  fingerprint.
- `php-guard` / `phpX.Y-guard` not found after `apt-get update` — the codename in
  `/etc/apt/sources.list.d/php-guard.list` does not match your release. Check
  `lsb_release -cs`.
- `apt-get install` reports unmet dependencies — run
  `sudo apt-get -f install`, then retry.
- Key expired — see [SECURITY.md](SECURITY.md) for the
  current key and rotation status.

## Security

Report vulnerabilities in the packaging or signing infrastructure per
[SECURITY.md](SECURITY.md). Do not open a public issue for security reports.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Support the project

If this plugin apt repo saves you time, you can support development:

- **GitHub Sponsors:** [github.com/sponsors/wieslawgolec](https://github.com/sponsors/wieslawgolec)
- **Buy Me a Coffee:** [buymeacoffee.com/wieslawgolec](https://buymeacoffee.com/wieslawgolec)
