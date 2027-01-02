# Provenance

This file maps each published APT package to the upstream source it was built
from. It is updated as part of every release and every daily build (see
`CHANGELOG.md`).

## Current packages

Rows are sorted newest first: the newest supported Ubuntu release first, and
within a release the newest package version first.

| APT version                  | Ubuntu codename | Architecture | Upstream tag   | Upstream commit                          | Built on   | Build script          |
|------------------------------|-----------------|--------------|----------------|------------------------------------------|------------|-----------------------|
| 0.0.4-1+ubuntu26.04 | resolute | amd64 | v0.0.4-alpha | a54e9f88efa47c6e6df5cafdb38e349cebc0e0f9 | 2026-12-31T04:36:15Z | `tools/package.sh` |
| 0.0.3-1+ubuntu26.04 | resolute | amd64 | v0.0.3-alpha | 02090d81eff6c6902f1140bf734526ac5f6e6630 | 2026-12-29T03:27:18Z | `tools/package.sh` |
| 0.0.2-1+ubuntu26.04 | resolute | amd64 | v0.0.2-alpha | 2e95ec1e775cb9db95f134551701e74d13d36187 | 2026-12-28T06:56:33Z | `tools/package.sh` |
| 0.0.1-1+ubuntu26.04 | resolute | amd64 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 | 2026-12-25T06:33:30Z | `tools/package.sh` |
| 0.0.4-1+ubuntu24.04 | noble | amd64 | v0.0.4-alpha | a54e9f88efa47c6e6df5cafdb38e349cebc0e0f9 | 2026-12-31T04:36:15Z | `tools/package.sh` |
| 0.0.3-1+ubuntu24.04 | noble | amd64 | v0.0.3-alpha | 02090d81eff6c6902f1140bf734526ac5f6e6630 | 2026-12-29T03:27:18Z | `tools/package.sh` |
| 0.0.2-1+ubuntu24.04 | noble | amd64 | v0.0.2-alpha | 2e95ec1e775cb9db95f134551701e74d13d36187 | 2026-12-28T06:56:33Z | `tools/package.sh` |
| 0.0.1-1+ubuntu24.04 | noble | amd64 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 | 2026-12-25T06:33:30Z | `tools/package.sh` |
| 0.0.4-1+ubuntu22.04 | jammy | amd64 | v0.0.4-alpha | a54e9f88efa47c6e6df5cafdb38e349cebc0e0f9 | 2026-12-31T04:36:15Z | `tools/package.sh` |
| 0.0.3-1+ubuntu22.04 | jammy | amd64 | v0.0.3-alpha | 02090d81eff6c6902f1140bf734526ac5f6e6630 | 2026-12-29T03:27:18Z | `tools/package.sh` |
| 0.0.2-1+ubuntu22.04 | jammy | amd64 | v0.0.2-alpha | 2e95ec1e775cb9db95f134551701e74d13d36187 | 2026-12-28T06:56:33Z | `tools/package.sh` |
| 0.0.1-1+ubuntu22.04 | jammy | amd64 | v0.0.1-alpha | 47108b27f9bdaedd0c1a63fa9c49805555c46657 | 2026-12-25T06:33:30Z | `tools/package.sh` |
| 0.0.4-1+ubuntu20.04 | focal | amd64 | v0.0.4-alpha | a54e9f88efa47c6e6df5cafdb38e349cebc0e0f9 | 2026-12-31T04:36:15Z | `tools/package.sh` |

Each PHP version produces a separate binary package (`php7.0-guard` through `php8.7-guard`). All share the same upstream commit and packaging revision.

## Daily builds (unstable)

Daily builds are built from the tip of the upstream `main` branch whenever it
changes (the repository checks daily; an unchanged upstream produces no build)
and are published to the `resolute-unstable`, `noble-unstable`,
`jammy-unstable` and `focal-unstable` suites. Only the newest build is kept:
each publish removes the previous one, so this table lists exactly one build.
There is no upstream tag — the commit is the identity of the build.
The `focal` rows are a best-effort backport: Ubuntu 20.04 is end-of-life,
so the packages are built in an `ubuntu:20.04` container with PHP compiled
from source, and the support is not guaranteed and may be discontinued at any time.

| APT version                  | Ubuntu codename | Upstream commit                          | Built on   | Build script          |
|------------------------------|-----------------|------------------------------------------|------------|-----------------------|
| 0.0.5~git20270102.1-1+ubuntu26.04 | resolute | c61c4f473ec91e57bcfbc6e73845105176575127 | 2027-01-02T08:43:41Z | `tools/package.sh` |
| 0.0.5~git20270102.1-1+ubuntu24.04 | noble | c61c4f473ec91e57bcfbc6e73845105176575127 | 2027-01-02T08:43:41Z | `tools/package.sh` |
| 0.0.5~git20270102.1-1+ubuntu22.04 | jammy | c61c4f473ec91e57bcfbc6e73845105176575127 | 2027-01-02T08:43:41Z | `tools/package.sh` |
| 0.0.5~git20270102.1-1+ubuntu20.04 | focal | c61c4f473ec91e57bcfbc6e73845105176575127 | 2027-01-02T08:43:41Z | `tools/package.sh` |

The version is `<upstream base>~git<YYYYMMDD>.<build>` for a version that has
not been released yet and `<upstream base>+git<YYYYMMDD>.<build>` once it has
(see the README's "Daily builds" section); `scripts/nightly-version.sh`
computes it. When the table is empty, no daily build is currently published.

## Source packages

Source packages (`.dsc`, `.orig.tar.*`, `.debian.tar.*`) are published under
`pool/<codename>/main/` alongside the binary `.deb` files and listed in
`dists/<codename>/main/source/Sources`. Users can retrieve them with:

```bash
apt-get source php8.6-guard
# or
apt-get source php-guard
```

Daily-build source packages are published the same way under
`pool/<codename>-unstable/main/`.

## How the binary was produced

The `.deb` files in `pool/` were produced by `tools/package.sh` (in the upstream
`php-guard` repository) from the upstream commit recorded above, on an Ubuntu
container matching the target release, with the PHP development packages for the
respective version. The exception is focal (20.04): no apt archive publishes
PHP for it anymore, so the PHP toolchain is compiled from source with the
upstream `tools/build-php-source.sh` before packaging. See
[BUILDING.md](BUILDING.md) for the exact steps and
how to regenerate source packages.
