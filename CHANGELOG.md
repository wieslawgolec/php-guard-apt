# Changelog

All notable changes to this APT repository are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.0.2] - 2026-12-28

### Added

- Published `php-guard` 0.0.2 (from tag `v0.0.2-alpha`, commit
  `2e95ec1e775cb9db95f134551701e74d13d36187`, built 2026-12-28T06:56:33Z)
  for Ubuntu 22.04 (jammy), 24.04 (noble), and 26.04 (resolute): binary
  packages `php7.0-guard` through `php8.7-guard` with matching source
  packages under `pool/<codename>/main/`.

### Changed

- Upstream 0.0.2 adds optional `field=pattern` conditions in rules and
  whitelists (`file`, `header`, `header.<Name>`, `user_agent`, ...), a
  `guard.max_arg_length` cap (64 KiB), CLI context in log lines, and
  switches the `guard.empty_rules_action` default to `block` (fail-closed).
  See the
  [upstream changelog](https://github.com/wieslawgolec/php-guard/blob/v0.0.2-alpha/CHANGELOG.md)
  for the full list of changes.

### Fixed

- `scripts/generate-docs.sh` no longer stamps every `PROVENANCE.md` and
  `README.md` package row with the currently dispatched release's tag,
  commit, and build date: metadata for already published versions is
  preserved from the committed `PROVENANCE.md`, and rows that cannot be
  attributed to any release fail the run instead of being guessed.
- `docs/templates/BUILDING.md.tmpl` no longer hardcodes the checkout tag
  and `VERSION`; `BUILDING.md` is now rendered from the latest released tag.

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
