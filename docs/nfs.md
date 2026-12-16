# NFS

The container can also share `/shared` over NFSv4 (port 2049). NFS is
read-only, and every client user is mapped to `std`, so no client can
write or act as root. NFSv3 is off.

NFS is on by default (`NFS_ENABLED=1`). Set `NFS_ENABLED=0` for SSH only.

## Privileges

The NFS server runs in the host kernel, so:

- the host needs the `nfsd` module: `sudo modprobe nfsd`;
- the container needs `--privileged` to mount the `nfsd` filesystem.
  `--cap-add SYS_ADMIN` instead should also work (not tested yet).

Without them the container stops with an error. The SSH side alone needs
none of this.

## ALLOWED_IP

`ALLOWED_IP` lists the clients allowed to mount: IPs, CIDRs or hostnames,
separated by spaces. It also says who may log in as `std` over
[SSH](sshfs.md#allowed_ip), where hostnames don't work. It is required;
without it the container refuses to start. Use `*` to allow everyone, on purpose.

```
docker run -d --name gamefs --privileged \
  -e ALLOWED_IP="192.168.1.0/24 10.0.0.5" \
  -p 2222:2222 -p 2049:2049 -v ./data:/shared gamefs
```

## Mounting

The export is the NFSv4 root, so mount `/`:

```
sudo mount -t nfs4 HOST:/ ~/mnt
```

Unmount with `sudo umount ~/mnt`.
