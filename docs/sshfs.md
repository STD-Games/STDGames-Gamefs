# SSH / sshfs

The container runs an SSH server on port 2222. It is the main way to reach
`/shared`, and it needs no special Docker rights.

## Users

| User | Default name (build arg) | Access |
|---|---|---|
| Admin | `admin` (`ADMIN_NAME`) | Shell, reads and writes `/shared`. `sudo` only if a password is set (`ADMIN_PASSWORD` or `ADMIN_PASSWORD_FILE`). |
| Restricted | `std` (`USER_NAME`) | SFTP only, read-only, starts in `/shared`, without a key. No shell, no commands. |

`std` is the user the launcher's `[storage.remote] sshfs` setting uses.

`admin` logs in with an SSH key only. Root login and every kind of forwarding
are off (see `sshd_hardening.conf`).

## ALLOWED_IP

`std` logs in without any key or password, so anyone can mount the games, but
only from the addresses in `ALLOWED_IP`:

```
-e ALLOWED_IP="192.168.1.0/24 203.0.113.7"
```

- Entries are IPs and CIDRs without host bits, separated by spaces. Hostnames
  only work for NFS. `*` allows everyone, on purpose.
- It is required: without it the container refuses to start.
- It must be the address the container sees. With rootless Docker, or IPv6
  clients on an IPv4-only Docker network, that is Docker's gateway for everyone.
- `admin` is not limited by it.

## Admin key

```
docker exec -i gamefs sh -c 'cat > /home/admin/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
```

Or bind-mount the file (`-v ./keys/admin:/home/admin/.ssh/authorized_keys:ro`).
The entrypoint fixes its owner and mode on start; with a read-only mount
it cannot, so make it owned by the user (or root) and not writable by
others.

Host keys are generated on the first start, so each container has its own.
They live in `/etc/ssh/hostkeys`; mount a volume there to keep them across
container re-creations.

## Mounting

```
sshfs -p 2222 admin@HOST:/shared ~/mnt   # read-write
sshfs -p 2222 std@HOST: ~/mnt            # read-only, no key
```

Unmount with `fusermount3 -u ~/mnt`.
