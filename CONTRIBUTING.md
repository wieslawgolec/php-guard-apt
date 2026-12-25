# Contributing

Issues and pull requests for this repository cover the **packaging and APT
distribution** of `php-guard`. Report bugs in `php-guard` itself to
https://github.com/wieslawgolec/php-guard.

## Useful contributions

- Reproducibility reports: build from source per `BUILDING.md` and compare
  against `SHA256SUMS`, then open an issue with the diff.
- Packaging fixes for `debian/` / `packaging/` and `scripts/`.
- Documentation fixes for the README and the files it links.

## Release checklist

1. Build the `.deb` (and source packages) per `BUILDING.md` from the tagged upstream commit.
2. Copy binaries and source packages into `pool/<codename>/main/`.
3. Regenerate APT metadata (`dists/`) with `scripts/update-repo.sh`.
4. Run `scripts/gen-checksums.sh` and commit `SHA256SUMS`.
5. Update `PROVENANCE.md` and `CHANGELOG.md`.
6. Commit and push; confirm GitHub Pages serves the updated `dists/` and
   `SHA256SUMS`.
