# Building from source

These steps reproduce package `.deb` files published in `pool/`.

## Requirements

- Ubuntu matching the target release (22.04 / jammy, 24.04 / noble, or 26.04 / resolute)
- `dpkg-dev`, `debhelper`, `devscripts`, `build-essential`
- The PHP development package for the target version (e.g. `php8.6-dev`, `php8.6-cli`)
- Network access to fetch upstream source (or a local checkout)

## From a local upstream checkout

```bash
git clone https://github.com/wieslawgolec/php-guard.git
cd php-guard
git checkout v0.0.1-alpha   # or the commit listed in PROVENANCE.md

# Build a single PHP version (example: 8.6)
export VERSION=0.0.1
export UBUNTU_RELEASE=24.04
./tools/package.sh 8.6
```

The resulting `.deb` is written to `pkg/`.

To also generate a source package that can be used with `dpkg-source` / `apt-get source`:

```bash
# After the binary build, or independently:
./tools/package.sh --source 8.6
```

## In a container

```bash
docker build -f Dockerfile.build -t php-guard-deb .
```

The build output is copied to `./out/`.

## Reproducibility

The build pins `SOURCE_DATE_EPOCH` to the upstream commit timestamp
(`1798177968` for the current tag). Fully byte-identical output is a goal,
not a current guarantee; known non-determinism (if any) is noted in the
release entry in [CHANGELOG.md](CHANGELOG.md).

To compare a local build against the published package:

```bash
sha256sum out/php*-guard_*.deb
grep php8.6-guard_ SHA256SUMS
```

## Build inputs

| Item                | Value                                               |
|---------------------|-----------------------------------------------------|
| Upstream commit     | `47108b27f9bdaedd0c1a63fa9c49805555c46657`                               |
| Upstream tag        | `v0.0.1-alpha`                                  |
| Ubuntu release      | 22.04 / 24.04 / 26.04 (per suite)                   |
| Architecture        | amd64                                               |
| SOURCE_DATE_EPOCH   | `1798177968` (2026-12-25T05:52:48Z) |
