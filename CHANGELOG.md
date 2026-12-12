# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `LICENSE`: the project is free software under the GNU GPL v3 (`GPL-3.0-only`).
- `test/smoke.sh`: SSH-only smoke test (key login, admin write, `std`
  read-only SFTP and no shell, no password login, NFS refused without
  `ALLOWED_IP`). Needs no privileges.
- CI (`.github/workflows/ci.yml`): shellcheck, hadolint, `docker build` and
  the smoke test.
- `CONTRIBUTING.md` (the launcher's, plus a Shell & Docker section),
  `docs/sshfs.md`, `docs/nfs.md`, this changelog.

### Changed

- Renamed from `nfstest` to `gamefs`: image and container names in the docs,
  and the build-time env file `/etc/nfstest.env` is now `/etc/gamefs.env`.
- Dockerfile `RUN` steps fail on any failing command of a pipe (`pipefail`).
- README is short and links to `docs/`; every env var and build arg is
  listed with its default.
