# SSH / sshfs

The container runs an SSH server on port 2222. It is the main way to reach
`/shared`, and it needs no special Docker rights.

## Users

| User | Default name (build arg) | Access |
|---|---|---|
| Admin | `admin` (`ADMIN_NAME`) | Shell, reads and writes `/shared`. `sudo` only if a password is set (`ADMIN_PASSWORD` or `ADMIN_PASSWORD_FILE`). |
| Restricted | `std` (`USER_NAME`) | SFTP only, read-only, starts in `/shared`. No shell, no commands. |

`std` is the user the launcher's `[storage.remote] sshfs` setting uses.

Logins use SSH keys only. Passwords, root login and every kind of
forwarding are off (see `sshd_hardening.conf`).

## Keys

Put a public key in each user's `authorized_keys`:

```
docker exec -i gamefs sh -c 'cat > /home/admin/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
docker exec -i gamefs sh -c 'cat > /home/std/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
```

Or bind-mount the files (`-v ./keys/std:/home/std/.ssh/authorized_keys:ro`).
The entrypoint fixes their owner and mode on start; with a read-only mount
it cannot, so make them owned by the user (or root) and not writable by
others.

Host keys are generated on the first start, so each container has its own.
They live in `/etc/ssh/hostkeys`; mount a volume there to keep them across
container re-creations.

## Mounting

```
sshfs -p 2222 admin@HOST:/shared ~/mnt   # read-write
sshfs -p 2222 std@HOST: ~/mnt            # read-only
```

Unmount with `fusermount3 -u ~/mnt`.
