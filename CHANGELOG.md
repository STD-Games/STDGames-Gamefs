# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `LICENSE`: the project is free software under the GNU GPL v3 (`GPL-3.0-only`).
- `test/smoke.sh`: SSH-only smoke test (admin key login and write, `std`
  keyless read-only SFTP and no shell, `ALLOWED_IP` required and enforced). Needs no privileges.
- CI (`.github/workflows/ci.yml`): shellcheck, hadolint, `docker build` and
  the smoke test. It then publishes the image to `ghcr.io/std-games/gamefs`:
  `latest` and `sha-<commit>` on every push to `main`, `vX.Y.Z` on a `v*` tag.
- `CONTRIBUTING.md` (the launcher's, plus a Shell & Docker section),
  `docs/sshfs.md`, `docs/nfs.md`, this changelog.

### Changed

- **Breaking:** `std` logs in over SSH without any key or password, from the
  addresses in `ALLOWED_IP` only. `ALLOWED_IP` is now required with
  `NFS_ENABLED=0` too. `std`'s `authorized_keys` is not used any more.

- Renamed from `nfstest` to `gamefs`: image and container names in the docs,
  and the build-time env file `/etc/nfstest.env` is now `/etc/gamefs.env`.
- Dockerfile `RUN` steps fail on any failing command of a pipe (`pipefail`).
- README is short and links to `docs/`; every env var and build arg is
  listed with its default.

### Fixed

- `ALLOWED_IP=*` reached NFS as the file names of `/`, not as "everyone".
