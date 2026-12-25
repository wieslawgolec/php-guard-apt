# Changelog

All notable changes to this APT repository are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.0.1] - 2026-12-25

### Added

- Published `php-guard` 0.0.1 (from tag `v0.0.1-alpha`) for Ubuntu 22.04 (jammy), 24.04 (noble), and 26.04 (resolute).
- Binary packages `php7.0-guard` through `php8.7-guard` for each suite.
- Source packages under `pool/<codename>/main/` (`.dsc`, `.orig.tar.gz`, `.debian.tar.xz`).
- `SHA256SUMS`, `PROVENANCE.md`, `BUILDING.md`, `SECURITY.md`, `CONTRIBUTING.md`.
- Fingerprint verification in the install script before importing the signing key.

### Changed

- Repository documentation restructured with verification steps, provenance, and security policy.
- `scripts/update-repo.sh` now also generates `Sources` indexes for source packages.
- Pool layout remains per-suite (`pool/<codename>/main/`) for compatibility with the existing release pipeline.

### Security

- Signing key fingerprint published and verified by the install path.
