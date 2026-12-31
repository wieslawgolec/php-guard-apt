# Changelog
All notable changes to this APT repository are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased 0.0.5-alpha]

## [0.0.4-alpha] - 2026-12-31

### Added

- Ubuntu 20.04 (focal) packages, published to the new suites `focal` (stable) and `focal-unstable` (daily builds), binary and source packages, same signing key. Stable packages arrive automatically with the next upstream release that carries `+ubuntu20.04` assets (they are built by the upstream release workflow since it switched to a container build with PHP compiled from source); the daily builds are produced by the new `build-focal` job of `.github/workflows/nightly.yml`, which runs in an `ubuntu:20.04` container and builds the PHP toolchain from source with the upstream `tools/build-php-source.sh` (php.net release tarballs, git master for 8.7) — GitHub retired the `ubuntu-20.04` runner image and no apt archive publishes PHP for focal anymore. The PHP builds for 7.0–8.6 are cached; 8.7 is rebuilt every run because it tracks git master.
- `install.sh` / `scripts/add-php-guard-repo.sh` accept Ubuntu 20.04 and print a warning that focal packages are a best-effort backport.
- **The focal backport support is not guaranteed and may stop at any time**: Ubuntu 20.04 itself has reached end of standard support (May 2025), so this is a best-effort service that can be discontinued without a deprecation period. This is documented in the README ("Supported releases"), PROVENANCE.md and BUILDING.md.
- Daily builds of the upstream `php-guard` `main` branch, published to the new suites `jammy-unstable`, `noble-unstable` and `resolute-unstable` (binary and source packages, same signing key). The repository checks daily, but a build is only produced when upstream actually changed since the last one — on an unchanged upstream the run stops before building and no commit is made. The suites hold exactly one build: each publish replaces the previous one. Opt in by adding the `<codename>-unstable` suite to `sources.list` (`install.sh --unstable` does it for you); the suites are marked `NotAutomatic` / `ButAutomaticUpgrades`, so nothing is installed from them until a daily build is installed explicitly (`apt-get install -t noble-unstable php8.6-guard`), after which `apt-get upgrade` follows the daily builds and moves to the stable release as soon as it is published.
- Daily-build versions carry the build date and a build number: `<version>~git<YYYYMMDD>.<build>` while the upstream version is unreleased (above the previous release, below the upcoming one) and `<version>+git<YYYYMMDD>.<build>` once it has been released (above that release). `scripts/nightly-version.sh` computes the version; re-running the workflow on the same day increases the build number.
- `nightly-state.env`: a committed record of which upstream commit the published daily build was built from. It is written in the same commit as the packages, so a run that fails before publishing does not advance it and the next run retries.
- `.github/workflows/nightly.yml` (scheduled daily, also manual): resolves the upstream commit, skips everything when upstream is unchanged, otherwise builds every PHP version for every supported Ubuntu release from that exact commit with the upstream `tools/package.sh`, and publishes through the shared scripts. Manual runs can force a build with the `force` input.
- `scripts/nightly-changed.sh` (build decision, self-heals when the state and the pools disagree), `scripts/nightly-state.sh` (state reader/writer), `scripts/nightly-version.sh`, `scripts/route-packages.sh` (routes built packages into the stable or the unstable pool; the unstable channel refuses incomplete or mixed builds), `scripts/rebuild-indexes.sh` (regenerates every suite, marking the unstable ones `NotAutomatic`).
- `tests/run-tests.sh`: self-contained tests for the version scheme, routing, index generation and docs rendering (50 checks), run by `.github/workflows/scripts.yml`.
- README: "Daily builds (unstable)" section with the version scheme, how to enable, install and leave the daily builds, and a table of the current build. PROVENANCE.md: "Daily builds" table mapping the current build to its upstream commit. BUILDING.md: how to reproduce a daily build.
- `install.sh` and `scripts/add-php-guard-repo.sh`: `--unstable` option adds the daily-build suite next to the stable one; unsupported Ubuntu releases are rejected before a broken sources entry is written.

### Fixed

- The README one-liner `curl -fsSL …/install.sh | sudo bash` returned 404: `install.sh` was never copied into the GitHub Pages artifact. It is now served alongside `KEY.gpg` and `SHA256SUMS`.
- A manual run of the "Update APT repository" workflow (no dispatch payload) failed at the docs step because no release metadata was supplied; it now resolves the tag, commit and publication time of the latest upstream release itself.
- The package routing step that was inline in `update-apt.yml` lives in `scripts/route-packages.sh` and is shared with the nightly workflow; `update-apt.yml` also regenerates the indexes of the daily-build suites so a stable release does not drop them from GitHub Pages.
- PROVENANCE.md and README.md sort their package tables newest first: the newest supported Ubuntu release first (26.04 → 20.04), and within a release the newest package version first (0.0.4 → 0.0.1), so the top row is the newest package for the newest supported release. `scripts/generate-docs.sh` now sorts the rows explicitly (Ubuntu release descending, then apt version descending) instead of following the path order of SHA256SUMS (which lists focal and the oldest release first); the daily-build tables and the collapsed README tables follow the same rule. The README "Supported releases" table, the suite enumerations and the codename list follow the same newest-first order, and the MD5SUMS verification snippet that had only been added to README.md (missing from `docs/templates/README.md.tmpl`, so the next docs regeneration would have dropped it) is back in the template. `tests/run-tests.sh` asserts the row order.

## [0.0.3] - 2026-12-29

### Added
- Published php-guard 0.0.3 (from tag v0.0.3-alpha, commit 02090d81eff6c6902f1140bf734526ac5f6e6630, built 2026-12-29T03:27:18Z) for Ubuntu 22.04 (jammy), 24.04 (noble), and 26.04 (resolute): binary packages php7.0-guard through php8.7-guard with matching source packages under pool/*/main/.

### Changed
- Upstream 0.0.3 adds an opt-in systemd service for the WeCom notifier, hooks `mail()`/`mb_send_mail()`, adds log-only hooks for `include`/`require` and `error_log()`, introduces staged per-rule logging (`action=log`) and richer log context (backtrace, request variables, HTTP referer), and includes request-isolation and logging-performance fixes. The security model is unchanged. See the [upstream changelog](https://github.com/wieslawgolec/php-guard/blob/v0.0.3-alpha/CHANGELOG.md) for the full list of changes.

## [0.0.2] - 2026-12-28

### Added
- Published php-guard 0.0.2 (from tag v0.0.2-alpha, commit 2e95ec1e775cb9db95f134551701e74d13d36187, built 2026-12-28T06:56:33Z) for Ubuntu 22.04 (jammy), 24.04 (noble), and 26.04 (resolute): binary packages php7.0-guard through php8.7-guard with matching source packages under pool/*/main/.

### Changed
- Upstream 0.0.2 adds optionalfield=pattern conditions in rules and whitelists (file, header, header., user_agent, ...), a guard.max_arg_length cap (64 KiB), CLI context in log lines, and switches the guard.empty_rules_action default to block (fail-closed). See the [upstream changelog](https://github.com/wieslawgolec/php-guard/blob/v0.0.2-alpha/CHANGELOG.md) for the full list of changes.

### Fixed
- scripts/generate-docs.sh no longer stamps every PROVENANCE.md and README.md package row with the currently dispatched release's tag, commit, and build date: metadata for already published versions is preserved from the committed PROVENANCE.md, and rows that cannot be attributed to any release fail the run instead of being guessed.
- docs/templates/BUILDING.md.tmpl no longer hardcodes the checkout tag and VERSION; BUILDING.md is now rendered from the latest released tag.

## [0.0.1] - 2026-12-25

### Added
- Published php-guard 0.0.1 (from tag v0.0.1-alpha) for Ubuntu 22.04 (jammy), 24.04 (noble), and 26.04 (resolute).
- Binary packagesphp7.0-guard through php8.7-guard for each suite.
- Source packages under pool/*/main/ (.dsc, .orig.tar.gz, .debian.tar.xz).
- SHA256SUMS, PROVENANCE.md, BUILDING.md, SECURITY.md, CONTRIBUTING.md.
- Fingerprint verification in the install script before importing the signing key.

### Changed
- Repository documentation restructured with verification steps, provenance, and security policy.
- scripts/update-repo.sh now also generates Sources indexes for source packages.
- Pool layout remains per-suite (pool/*/main/) for compatibility with the existing release pipeline.

### Security
- Signing key fingerprint published and verified by the install path.
