# Building from source

These steps reproduce package `.deb` files published in `pool/`.

## Requirements

- Ubuntu matching the target release (20.04 / focal, 22.04 / jammy, 24.04 / noble, or 26.04 / resolute)
- `dpkg-dev`, `debhelper`, `devscripts`, `build-essential`
- The PHP development package for the target version (e.g. `php8.6-dev`, `php8.6-cli`) — on focal, PHP is compiled from source instead; see [Ubuntu 20.04 (focal)](#ubuntu-2004-focal)
- Network access to fetch upstream source (or a local checkout)

## From a local upstream checkout

```bash
git clone https://github.com/wieslawgolec/php-guard.git
cd php-guard
git checkout v0.0.3-alpha   # or the commit listed in PROVENANCE.md

# Build a single PHP version (example: 8.6)
export VERSION=0.0.3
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

## Ubuntu 20.04 (focal)

Ubuntu 20.04 is end-of-life, so the packages for it are a best-effort
backport that is not guaranteed and may stop at any time (see the README,
"Supported releases"). No apt archive publishes PHP for focal anymore, and
GitHub retired its `ubuntu-20.04` runner image, so the PHP toolchain is
compiled from source with the upstream `tools/build-php-source.sh` (php.net
release tarballs; current git master for 8.7) — the same way the release and
nightly workflows build it. The script is idempotent and installs each PHP
version under `/usr/local/php/<X.Y>`:

```bash
docker run --rm -v "$PWD:/w" -w /w ubuntu:20.04 bash -euc '
  apt-get update
  apt-get install -y --no-install-recommends ca-certificates curl git python3 \
    build-essential autoconf bison pkg-config re2c
  git clone https://github.com/wieslawgolec/php-guard.git /upstream
  cd /upstream
  export VERSION=0.0.3 UBUNTU_RELEASE=20.04
  bash tools/build-php-source.sh 8.6
  export PATH="/usr/local/php/8.6/bin:/usr/local/php/8.6/deps/bin:$PATH"
  bash tools/package.sh --source 8.6
  cp -a pkg /w/out-focal
'
```

The resulting files are copied to `./out-focal/`. `deps/bin` on the `PATH`
exposes the autoconf 2.72 the source build installs for PHP 8.7 (its
`phpize.m4` needs autoconf >= 2.71 while focal ships 2.69); for the other
branches the directory simply does not exist and is ignored.

## Reproducibility

The build pins `SOURCE_DATE_EPOCH` to the upstream commit timestamp
(`1798513907` for the current tag). Fully byte-identical output is a goal,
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
| Upstream commit     | `02090d81eff6c6902f1140bf734526ac5f6e6630`                               |
| Upstream tag        | `v0.0.3-alpha`                                  |
| Ubuntu release      | 20.04 / 22.04 / 24.04 / 26.04 (per suite)           |
| Architecture        | amd64                                               |
| SOURCE_DATE_EPOCH   | `1798513907` (2026-12-29T03:11:47Z) |

These inputs describe the latest **stable release**. Daily builds are built
from the upstream `main` commit recorded in the "Daily builds" table of
[PROVENANCE.md](PROVENANCE.md).

## Reproducing a daily build

Daily builds use the same `tools/package.sh`; only the version differs. Check
out the commit listed for the build in [PROVENANCE.md](PROVENANCE.md) and pass
the APT version from the same table as `VERSION` (the part before
`+ubuntuXX.YY`):

```bash
git clone https://github.com/wieslawgolec/php-guard.git
cd php-guard
git checkout <commit from PROVENANCE.md>

export VERSION=0.0.4~git20261231.1      # the APT version without -<rev>+ubuntuXX.YY
export DEB_REV=1
export UBUNTU_RELEASE=24.04
./tools/package.sh --source 8.6
```

The result is `pkg/php8.6-guard_${VERSION}-${DEB_REV}+ubuntu24.04_amd64.deb`,
byte-for-byte comparable with the file in `pool/noble-unstable/main/`. For a
focal daily build, export `UBUNTU_RELEASE=20.04` and build the PHP toolchain
from source first (see [Ubuntu 20.04 (focal)](#ubuntu-2004-focal)). To
compute the version the nightly workflow would use today, run
`scripts/nightly-version.sh --upstream-version <GUARD_VERSION from guard.c>`
in this repository.
