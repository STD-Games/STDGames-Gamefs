# gamefs

Alpine container that shares games in `/shared` two ways:

- **SSH/SFTP on port 2222** (use it with sshfs). `admin` reads and writes, `std` only reads.
- **NFSv4 on port 2049**, read-only. Every client is mapped to `std`.

`std` needs no key and no password: its IP address must be in `ALLOWED_IP`.
`admin` logs in with an SSH key.

## Build

```
docker build -t gamefs .
```

Or pull it: CI publishes the image to `ghcr.io/std-games/gamefs`, as `latest`
and `sha-<commit>` on every push to `main`, and `vX.Y.Z` on a `v*` tag.

## Run

SSH/sshfs only (no special rights needed):

```
docker run -d --name gamefs -e NFS_ENABLED=0 \
  -e ALLOWED_IP="192.168.1.0/24" \
  -p 2222:2222 -v ./data:/shared gamefs
```

With NFS (the host needs the `nfsd` module: `sudo modprobe nfsd`):

```
docker run -d --name gamefs --privileged \
  -e ALLOWED_IP=192.168.1.0/24 \
  -p 2222:2222 -p 2049:2049 -v ./data:/shared gamefs
```

Then mount: see the docs.

## Docs

- [docs/sshfs.md](docs/sshfs.md): users, keys, mounting with sshfs.
- [docs/nfs.md](docs/nfs.md): privileges, `ALLOWED_IP`, mounting with NFS.
- [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md).

## Options

Environment variables (at run time):

| Variable | Default | Meaning |
|---|---|---|
| `NFS_ENABLED` | `1` | `1` runs the NFS server (needs `--privileged`), `0` for SSH only. |
| `ALLOWED_IP` | none | Required. Who may read `/shared`, over SSH as `std` and over NFS: IPs and CIDRs, space-separated (hostnames work for NFS only). `*` allows everyone. |
| `ADMIN_PASSWORD` | none | Admin password, used only for `sudo`. Without one, admin has no sudo. |
| `ADMIN_PASSWORD_FILE` | none | Same, read from a file (e.g. a Docker secret). Wins over `ADMIN_PASSWORD`. |

Build args (`docker build --build-arg NAME=value`):

| Arg | Default | Meaning |
|---|---|---|
| `ADMIN_NAME` | `admin` | Admin user name. |
| `ADMIN_UID` | `1001` | Admin user id (owns `/shared`). |
| `ADMIN_GID` | `1001` | Admin group id. |
| `USER_NAME` | `std` | Read-only user name (also the NFS identity). |
| `PUID` | `1000` | Read-only user id. |
| `PGID` | `100` | Read-only user group id. |

## Test

```
docker build -t gamefs . && test/smoke.sh
```

Checks the SSH side without privileges; NFS is not covered.

## License

GPL-3.0-only. See [LICENSE](LICENSE).
