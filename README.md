# nfstest

Alpine container that shares `/shared` two ways:

- **SSH/SFTP on port 2222** (use it with sshfs). `admin` can read and write. `std` can only read.
- **NFSv4 on port 2049**, read-only. Every client is mapped to `std`.

Logins use SSH keys only.

## Build

```
docker build -t nfstest .
```

## Run

SSH/sshfs only (no special rights needed):

```
docker run -d --name nfstest -e NFS_ENABLED=0 \
  -p 2222:2222 -v ./data:/shared nfstest
```

With NFS (the host needs the `nfsd` module: `sudo modprobe nfsd`):

```
docker run -d --name nfstest --privileged \
  -e ALLOWED_IP=192.168.1.0/24 \
  -p 2222:2222 -p 2049:2049 -v ./data:/shared nfstest
```

`--cap-add SYS_ADMIN` instead of `--privileged` should also work (not tested yet).

## Add your SSH key

```
docker exec -i nfstest sh -c 'cat > /home/admin/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
```

Use `/home/std/...` for the read-only user.

## Mount

```
sshfs -p 2222 admin@HOST:/shared ~/mnt          # read-write
sshfs -p 2222 std@HOST: ~/mnt                   # read-only
sudo mount -t nfs4 HOST:/ ~/mnt                 # read-only NFS
```

## Options

| Variable | Meaning |
|---|---|
| `ALLOWED_IP` | NFS clients (IPs, CIDRs or hostnames, space-separated). Required with NFS. Use `*` to allow everyone. |
| `NFS_ENABLED` | `1` (default) or `0` for SSH only. |
| `ADMIN_PASSWORD` / `ADMIN_PASSWORD_FILE` | Admin password, used only for `sudo`. Without one, admin has no sudo. |

Build args: `ADMIN_NAME`, `ADMIN_UID`, `ADMIN_GID`, `USER_NAME`, `PUID`, `PGID`.
