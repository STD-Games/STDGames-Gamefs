#!/bin/bash
#
# Smoke test of the SSH/sshfs side. Needs no privileges: the container runs
# with NFS_ENABLED=0. NFS itself needs --privileged and is not tested here.
#
# Usage: test/smoke.sh [IMAGE]   (default: gamefs, build it first)

set -euo pipefail

IMAGE="${1:-gamefs}"
NAME="gamefs-smoke-$$"
tmp="$(mktemp -d)"

cleanup() {
    docker rm -f "$NAME" "$NAME-nfs" >/dev/null 2>&1 || true
    rm -rf "$tmp"
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok: $*"; }

# NFS without ALLOWED_IP must refuse to start (checked before any privilege
# is needed).
if docker run --rm --name "$NAME-nfs" "$IMAGE" >/dev/null 2>&1; then
    fail "container started with NFS enabled and no ALLOWED_IP"
fi
pass "NFS without ALLOWED_IP is refused"

ssh-keygen -q -t ed25519 -N '' -C '' -f "$tmp/key"

docker run -d --name "$NAME" -e NFS_ENABLED=0 -p 127.0.0.1::2222 "$IMAGE" >/dev/null
for user in admin std; do
    docker exec -i "$NAME" sh -c "cat > /home/$user/.ssh/authorized_keys" < "$tmp/key.pub"
done
port="$(docker port "$NAME" 2222/tcp | head -n1)"
port="${port##*:}"

ssh_opts=(-i "$tmp/key" -p "$port" -o BatchMode=yes -o IdentitiesOnly=yes
          -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o LogLevel=ERROR -o ConnectTimeout=5)
sftp_opts=(-i "$tmp/key" -P "$port" -o BatchMode=yes -o IdentitiesOnly=yes
           -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
           -o LogLevel=ERROR -o ConnectTimeout=5)

ready=0
for _ in $(seq 30); do
    if ssh "${ssh_opts[@]}" admin@127.0.0.1 true 2>/dev/null; then
        ready=1
        break
    fi
    sleep 1
done
[ "$ready" = 1 ] || { docker logs "$NAME" >&2; fail "sshd not reachable on port $port"; }
pass "admin logs in with a key"

ssh "${ssh_opts[@]}" admin@127.0.0.1 'echo hello > /shared/hello.txt' ||
    fail "admin cannot write to /shared"
pass "admin writes to /shared"

echo "get hello.txt $tmp/hello.txt" | sftp "${sftp_opts[@]}" -b - std@127.0.0.1 >/dev/null ||
    fail "std cannot read over SFTP"
[ "$(cat "$tmp/hello.txt")" = hello ] || fail "std read wrong content"
pass "std reads /shared over SFTP"

echo x > "$tmp/upload.txt"
if echo "put $tmp/upload.txt upload.txt" | sftp "${sftp_opts[@]}" -b - std@127.0.0.1 >/dev/null 2>&1; then
    fail "std could write over SFTP"
fi
pass "std cannot write"

out="$(ssh "${ssh_opts[@]}" std@127.0.0.1 'echo shell-marker' </dev/null 2>/dev/null || true)"
[[ "$out" != *shell-marker* ]] || fail "std got a shell"
pass "std has no shell"

if ssh -p "$port" -o BatchMode=yes -o PubkeyAuthentication=no \
       -o PreferredAuthentications=password,keyboard-interactive \
       -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
       -o LogLevel=ERROR admin@127.0.0.1 true 2>/dev/null; then
    fail "login without a key succeeded"
fi
pass "no password login"

echo "all smoke tests passed"
