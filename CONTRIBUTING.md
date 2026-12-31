# Contributing

Issues and pull requests for this repository cover the **packaging and APT
distribution** of `php-guard`. Report bugs in `php-guard` itself to
https://github.com/wieslawgolec/php-guard.

## Useful contributions

- Reproducibility reports: build from source per `BUILDING.md` and compare
  against `SHA256SUMS`, then open an issue with the diff.
- Packaging fixes for `debian/` / `packaging/` and `scripts/`.
- Documentation fixes for the README and the files it links.
- Changes to `scripts/` and `docs/templates/` should keep `bash tests/run-tests.sh`
  green; it needs only `dpkg-dev` (`apt-utils` is optional).

## Repository layout

- `pool/<codename>/main/` — stable releases, one directory per Ubuntu release
  (`focal`, `jammy`, `noble`, `resolute`). Every published release is kept.
  `focal` (20.04) is a best-effort backport: Ubuntu 20.04 is end-of-life, so
  the packages are built in an `ubuntu:20.04` container with PHP compiled
  from source, and the support is not guaranteed and may stop at any time.
- `pool/<codename>-unstable/main/` — daily builds of the upstream `main`
  branch. Exactly one build is kept; each nightly run replaces the previous one.
- `dists/` — APT indexes, generated (`scripts/rebuild-indexes.sh`) and signed
  during the publish workflows; not committed.
- `docs/templates/` — sources of `README.md`, `PROVENANCE.md` and `BUILDING.md`,
  rendered by `scripts/generate-docs.sh` from `SHA256SUMS` and the committed
  provenance. Edit the templates, not the rendered files.

## Release checklist (stable)

Releases normally arrive through the `php-guard-release` dispatch sent by the
upstream release workflow (`.github/workflows/update-apt.yml`), which performs
these steps automatically:

1. Build the `.deb` (and source packages) per `BUILDING.md` from the tagged upstream commit.
2. Copy binaries and source packages into `pool/<codename>/main/`
   (`scripts/route-packages.sh --channel stable`).
3. Regenerate APT metadata (`dists/`) with `scripts/rebuild-indexes.sh`.
4. Run `scripts/gen-checksums.sh` and commit `SHA256SUMS` and `MD5SUMS`.
5. Update `PROVENANCE.md` and `CHANGELOG.md` (the metadata files are rendered by
   `scripts/generate-docs.sh`; `CHANGELOG.md` is edited by hand).
6. Commit and push; confirm GitHub Pages serves the updated `dists/`,
   `SHA256SUMS` and `MD5SUMS`.

## Daily builds (unstable)

`.github/workflows/nightly.yml` runs every night and on demand. It builds the
tip of the upstream `main` branch for every PHP version and Ubuntu release and
publishes the result to the `<codename>-unstable` suites — but only when
upstream actually changed:

- `scripts/nightly-changed.sh` compares the upstream commit with
  `nightly-state.env` (the commit of the currently published build, committed
  next to its packages). Unchanged upstream → the run stops after the prepare
  job: no build, no commit, no Pages deployment. Manual runs can force a
  build with the `force` input.
- `scripts/nightly-version.sh` derives the version from the upstream version in
  `guard.c` and the latest stable release (see the README's "Daily builds"
  section for the scheme).
- `scripts/route-packages.sh --channel unstable` removes the previous daily
  build before copying the new one and refuses incomplete or mixed sets.
- `nightly-state.env` is updated in the same commit as the packages, so a run
  that fails before publishing does not advance the state and the next run
  retries.
- If any build job fails, nothing is published and the previous build stays.

Do not add daily builds to the stable suites or keep more than one daily build
in the repository: each build is about 6 MB of packages committed to git, and
the unstable suites are meant to track the current upstream state only.
