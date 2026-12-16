#!/bin/bash
#
# Environment variables:
#   ALLOWED_IP           Who may read /shared, without any key: over SSH as
#                        the std user, and over NFS. IPs, CIDRs or (NFS only)
#                        hostnames, separated by spaces. Required. Use '*' to
#                        allow everyone, explicitly.
#   NFS_ENABLED          1 (default) to run the NFS server, 0 for SSH/sshfs
#                        only. NFS needs --privileged; SSH alone does not.
#   ADMIN_PASSWORD       Admin password, used only for sudo (SSH is key-only).
#   ADMIN_PASSWORD_FILE  Same, read from a file (e.g. a Docker secret).
#                        Without a password, admin has no sudo.

set -euo pipefail

log() { echo "[entrypoint] $*"; }
die() { echo "[entrypoint] ERROR: $*" >&2; exit 1; }

# shellcheck source=/dev/null
source /etc/gamefs.env   # ADMIN_NAME, USER_NAME (set at build time)

SHARED_DIR=/shared
NFS_ENABLED="${NFS_ENABLED:-1}"

# `read` splits on spaces without expanding '*' to file names.
read -ra allowed <<< "${ALLOWED_IP:-}"
[ "${#allowed[@]}" -gt 0 ] ||
    die "ALLOWED_IP is required (IPs or CIDRs; '*' to allow everyone)"
for client in "${allowed[@]}"; do
    [[ "$client" =~ ^[A-Za-z0-9.:/*?_-]+$ ]] || die "invalid ALLOWED_IP entry: $client"
done

# --- Passwords -------------------------------------------------------------

admin_password=""
if [ -n "${ADMIN_PASSWORD_FILE:-}" ]; then
    [ -r "$ADMIN_PASSWORD_FILE" ] || die "cannot read ADMIN_PASSWORD_FILE ($ADMIN_PASSWORD_FILE)"
    admin_password="$(<"$ADMIN_PASSWORD_FILE")"
elif [ -n "${ADMIN_PASSWORD:-}" ]; then
    admin_password="$ADMIN_PASSWORD"
fi
unset ADMIN_PASSWORD ADMIN_PASSWORD_FILE

if [ -n "$admin_password" ]; then
    case "$admin_password" in
        *$'\n'*) die "ADMIN_PASSWORD must be a single line" ;;
    esac
    # chpasswd hashes the password (SHA-512); it is never stored in clear.
    printf '%s:%s\n' "$ADMIN_NAME" "$admin_password" | chpasswd -c sha512 >/dev/null 2>&1 ||
        die "could not set the admin password"
    log "admin password set (sudo enabled)"
else
    # '*' = no usable password, but the account is not locked, so key login works.
    printf '%s:*\n' "$ADMIN_NAME" | chpasswd -e >/dev/null 2>&1 ||
        die "could not unlock the admin account"
    log "no ADMIN_PASSWORD given: admin can log in with a key but cannot sudo"
fi
unset admin_password

# The restricted user has an empty password: sshd lets it in without any key,
# from ALLOWED_IP only (below).
passwd -d "$USER_NAME" >/dev/null 2>&1 ||
    die "could not empty the password of $USER_NAME"

# --- SSH -------------------------------------------------------------------

# authorized_keys must belong to the user (or root) and not be writable by
# others, or sshd ignores it. A read-only bind mount cannot be fixed here.
keys="/home/$ADMIN_NAME/.ssh/authorized_keys"
if [ -f "$keys" ]; then
    if ! { chown "$ADMIN_NAME:$(id -gn "$ADMIN_NAME")" "$keys" 2>/dev/null &&
           chmod 600 "$keys" 2>/dev/null; }; then
        log "WARNING: could not fix permissions of $keys (read-only mount?)"
    fi
else
    log "no $keys: $ADMIN_NAME cannot log in over SSH"
fi

# Who may log in: admin from anywhere (with a key), std from ALLOWED_IP.
{
    echo "# Written by the entrypoint from ALLOWED_IP."
    echo "AllowUsers $ADMIN_NAME"
    for client in "${allowed[@]}"; do
        case "$client" in
            # A lone IPv6 address is compared as text: a /128 is not.
            *:*/*) ;;
            *:*) client+=/128 ;;
            *[!0-9./*?]*) log "WARNING: ALLOWED_IP hostname $client works for NFS only, not SSH" ;;
        esac
        echo "AllowUsers $USER_NAME@$client"
    done
} > /etc/ssh/sshd_config.d/00-allowed.conf

# Host keys unique to this container, created once.
[ -f /etc/ssh/hostkeys/ssh_host_ed25519_key ] ||
    ssh-keygen -q -t ed25519 -N '' -C '' -f /etc/ssh/hostkeys/ssh_host_ed25519_key
[ -f /etc/ssh/hostkeys/ssh_host_rsa_key ] ||
    ssh-keygen -q -t rsa -b 4096 -N '' -C '' -f /etc/ssh/hostkeys/ssh_host_rsa_key

/usr/sbin/sshd -t || die "invalid sshd configuration (bad ALLOWED_IP entry?)"
log "$USER_NAME logs in without a key from: ${allowed[*]}"

# --- NFS (v4 only, read-only) ------------------------------------------------

start_nfs() {
    local uid gid clients=""
    uid="$(id -u "$USER_NAME")"
    gid="$(id -g "$USER_NAME")"

    local client
    for client in "${allowed[@]}"; do
        # Read-only, every client user mapped to $USER_NAME (no root access).
        # 'insecure' (non-privileged client ports) is harmless with all_squash.
        clients+=" ${client}(ro,sync,no_subtree_check,all_squash,anonuid=${uid},anongid=${gid},insecure,fsid=0)"
    done
    echo "${SHARED_DIR}${clients}" > /etc/exports

    mountpoint -q /proc/fs/nfsd || mount -t nfsd nfsd /proc/fs/nfsd ||
        die "cannot mount the nfsd filesystem (run the container with --privileged, or NFS_ENABLED=0)"

    log "starting NFS server (v4 only) for: ${allowed[*]}"
    rpcbind
    exportfs -ra
    rpc.mountd --no-nfs-version 3
    rpc.nfsd --no-nfs-version 3 8
}

stop_nfs() {
    exportfs -ua 2>/dev/null || true
    rpc.nfsd 0 2>/dev/null || true
    pkill rpc.mountd 2>/dev/null || true
    pkill rpcbind 2>/dev/null || true
}

case "$NFS_ENABLED" in
    1) start_nfs ;;
    0) log "NFS disabled" ;;
    *) die "NFS_ENABLED must be 0 or 1" ;;
esac

# --- Run -----------------------------------------------------------------

sshd_pid=""
# Called by the trap below.
# shellcheck disable=SC2329
shutdown() {
    log "stopping"
    [ -n "$sshd_pid" ] && kill -TERM "$sshd_pid" 2>/dev/null || true
    [ "$NFS_ENABLED" = 1 ] && stop_nfs
    exit 0
}
trap shutdown TERM INT

log "starting SSH server on port 2222"
/usr/sbin/sshd -D -e &
sshd_pid=$!

status=0
wait "$sshd_pid" || status=$?
log "sshd exited with status $status"
[ "$NFS_ENABLED" = 1 ] && stop_nfs
exit "$status"
