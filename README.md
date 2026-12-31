# php-guard APT repository

Signed APT repository for [`php-guard`](https://github.com/wieslawgolec/php-guard),
served from GitHub Pages.

## Table of contents

- [What is php-guard](#what-is-php-guard)
- [Supported releases](#supported-releases)
- [Installation](#installation)
- [Daily builds (unstable)](#daily-builds-unstable)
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

| Ubuntu release | Codename  | Architecture | Status                 |
|----------------|-----------|--------------|------------------------|
| 26.04          | resolute  | amd64        | supported              |
| 24.04          | noble     | amd64        | supported              |
| 22.04          | jammy     | amd64        | supported              |
| 20.04          | focal     | amd64        | backport (best effort) |

Releases are dropped when upstream `php-guard` stops supporting them or when
the Ubuntu release reaches end of standard support. Removals are announced in
[CHANGELOG.md](CHANGELOG.md).

> **Ubuntu 20.04 (focal) is a best-effort backport.** Ubuntu 20.04 has reached
> end of standard support (May 2025), and GitHub retired its hosted runner
> while the PHP apt archives stopped publishing for it, so the focal packages
> are built in an `ubuntu:20.04` container with PHP compiled from source (see
> [BUILDING.md](BUILDING.md)). This backport support is **not guaranteed and
> may stop at any time** — it can be discontinued without notice, so do not
> build anything long-term on it.

The same four releases receive [daily builds](#daily-builds-unstable) in the
`resolute-unstable`, `noble-unstable`, `jammy-unstable` and `focal-unstable`
suites.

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

Then add the repository (replace `noble` with your release codename: `resolute`, `noble`, `jammy`, or `focal`):

```bash
echo "deb [signed-by=/etc/apt/keyrings/php-guard.gpg arch=amd64] \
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

## Daily builds (unstable)

Whenever the upstream `main` branch of `php-guard` changes, a build of it is
published to a separate suite per Ubuntu release. The repository is checked
every night, but on a day when upstream is unchanged nothing is built and
nothing is committed — a new build appears exactly when there is new code.
The suites hold **exactly one build**: each publish replaces the previous
one, so the repository never accumulates daily builds. Use them to test the
next release before it is tagged; they are unsupported and may be broken.

### Version scheme

A daily build is versioned after the upstream version it was built from, plus
the build date (UTC) and a build number:

| Situation                                   | APT version                      | Sorts                                    |
|---------------------------------------------|----------------------------------|------------------------------------------|
| upstream version not released yet           | `0.0.4~git20261231.1-1+ubuntu24.04` | above `0.0.3`, **below** `0.0.4`      |
| upstream version already released           | `0.0.4+git20270105.1-1+ubuntu24.04` | **above** `0.0.4`, below `0.0.5`      |

`~` sorts before the plain version and `+` after it, so publishing a release
always supersedes the daily builds of that version and a daily build of an
unreleased version always upgrades from the previous release. The build
number is `1` for the first build of a day and increases when the workflow
is re-run on the same day.

### Enabling the daily builds

Add the `-unstable` suite next to the stable one (keep the stable line: it is
what the daily build falls back to once the release is published). The
signing key is the same.

```bash
echo "deb [signed-by=/etc/apt/keyrings/php-guard.gpg arch=amd64] \
https://wieslawgolec.github.io/php-guard-apt noble-unstable main" \
  | sudo tee /etc/apt/sources.list.d/php-guard-unstable.list
sudo apt-get update
```

The unstable suites are marked `NotAutomatic` / `ButAutomaticUpgrades`, so
adding the line changes nothing on its own. Install a daily build explicitly:

```bash
apt-cache policy php8.6-guard               # shows the unstable candidate
sudo apt-get install -t noble-unstable php8.6-guard
```

From then on `apt-get upgrade` moves the installed daily build to the newest
one, and to the stable release as soon as it is published (its version is
higher). To return to the stable release, remove the unstable entry, run
`apt-get update` and install the stable version explicitly:

```bash
sudo rm /etc/apt/sources.list.d/php-guard-unstable.list
sudo apt-get update
apt-cache policy php8.6-guard               # lists the stable version(s)
sudo apt-get install php8.6-guard=<stable version>
```

To add both suites in one go, run the installer with `--unstable`:

```bash
curl -fsSL https://wieslawgolec.github.io/php-guard-apt/install.sh | sudo bash -s -- --unstable
```

### Current daily build

| APT package version          | Built from (`main` commit)          | Built on                            |
|------------------------------|-------------------------------------|-------------------------------------|
| 0.0.5~git20261231.1-1+ubuntu2X.04 | 4731e0d1fe0f08deedabebff96230ed97e25ffe1 | 2026-12-31T10:32:41Z |

Source packages are published alongside the binaries. See
[PROVENANCE.md](PROVENANCE.md) for the per-suite mapping and
[BUILDING.md](BUILDING.md) for reproducing a daily build.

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

The same file set is also published as MD5, for environments without SHA-256
tooling:

```bash
curl -fsSLO https://wieslawgolec.github.io/php-guard-apt/MD5SUMS
md5sum -c MD5SUMS --ignore-missing
```

Optional: verify the package signature itself with `debsig-verify`. This
requires a debsig policy in `/etc/debsig/policies/02C16DC0E54DFF6C/`. See
`man debsig-verify` for the policy format.

## Package provenance

Each published package corresponds to a specific upstream commit. The tables
in this README and in [PROVENANCE.md](PROVENANCE.md) are sorted newest first:
the newest supported Ubuntu release first, and within a release the newest
package version first.

| APT package version          | Upstream tag     | Built from                          |
|------------------------------|------------------|-------------------------------------|
| 0.0.4-1+ubuntu2X.04 | v0.0.4-alpha | a54e9f88efa47c6e6df5cafdb38e349cebc0e0f9 |
| 0.0.3-1+ubuntu2X.04 | v0.0.3-alpha | 02090d81eff6c6902f1140bf734526ac5f6e6630 |
| 0.0.2-1+ubuntu2X.04 | v0.0.2-alpha | 2e95ec1e775cb9db95f134551701e74d13d36187 |
| 0.0.1-1+ubuntu2X.04 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 |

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
