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
    docker rm -f "$NAME" "$NAME-bad" "$NAME-closed" >/dev/null 2>&1 || true
    rm -rf "$tmp"
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok: $*"; }

# No ALLOWED_IP, or a bad one, must refuse to start (checked before any
# privilege is needed).
for bad in "" "10.0.0.5/24" "10.0.0.1;x"; do
    if docker run --rm --name "$NAME-bad" -e NFS_ENABLED=0 -e ALLOWED_IP="$bad" \
           "$IMAGE" >/dev/null 2>&1; then
        fail "container started with ALLOWED_IP='$bad'"
    fi
done
pass "a missing or bad ALLOWED_IP is refused"

ssh-keygen -q -t ed25519 -N '' -C '' -f "$tmp/key"

docker run -d --name "$NAME" -e NFS_ENABLED=0 -e ALLOWED_IP='*' -p 127.0.0.1::2222 "$IMAGE" >/dev/null
docker exec -i "$NAME" sh -c "cat > /home/admin/.ssh/authorized_keys" < "$tmp/key.pub"
port="$(docker port "$NAME" 2222/tcp | head -n1)"
port="${port##*:}"

ssh_opts=(-i "$tmp/key" -o BatchMode=yes -o IdentitiesOnly=yes
          -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o LogLevel=ERROR -o ConnectTimeout=5)
# No key and no password: how the launcher logs in as std.
sftp_opts=(-o BatchMode=yes -o PubkeyAuthentication=no
           -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
           -o LogLevel=ERROR -o ConnectTimeout=5)

ready=0
for _ in $(seq 30); do
    if ssh "${ssh_opts[@]}" -p "$port" admin@127.0.0.1 true 2>/dev/null; then
        ready=1
        break
    fi
    sleep 1
done
[ "$ready" = 1 ] || { docker logs "$NAME" >&2; fail "sshd not reachable on port $port"; }
pass "admin logs in with a key"

ssh "${ssh_opts[@]}" -p "$port" admin@127.0.0.1 'echo hello > /shared/hello.txt' ||
    fail "admin cannot write to /shared"
pass "admin writes to /shared"

echo "get hello.txt $tmp/hello.txt" | sftp "${sftp_opts[@]}" -P "$port" -b - std@127.0.0.1 >/dev/null ||
    fail "std cannot read over SFTP without a key"
[ "$(cat "$tmp/hello.txt")" = hello ] || fail "std read wrong content"
pass "std reads /shared over SFTP without a key"

echo x > "$tmp/upload.txt"
if echo "put $tmp/upload.txt upload.txt" | sftp "${sftp_opts[@]}" -P "$port" -b - std@127.0.0.1 >/dev/null 2>&1; then
    fail "std could write over SFTP"
fi
pass "std cannot write"

out="$(ssh "${ssh_opts[@]}" -p "$port" std@127.0.0.1 'echo shell-marker' </dev/null 2>/dev/null || true)"
[[ "$out" != *shell-marker* ]] || fail "std got a shell"
pass "std has no shell"

if ssh -p "$port" -o BatchMode=yes -o PubkeyAuthentication=no \
       -o PreferredAuthentications=password,keyboard-interactive \
       -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
       -o LogLevel=ERROR admin@127.0.0.1 true 2>/dev/null; then
    fail "admin login without a key succeeded"
fi
pass "admin needs a key"

# From an address outside ALLOWED_IP, std is refused and admin still works.
docker run -d --name "$NAME-closed" -e NFS_ENABLED=0 -e ALLOWED_IP="192.0.2.0/24 2001:db8::1" \
    -p 127.0.0.1::2222 "$IMAGE" >/dev/null
docker exec -i "$NAME-closed" sh -c "cat > /home/admin/.ssh/authorized_keys" < "$tmp/key.pub"
port="$(docker port "$NAME-closed" 2222/tcp | head -n1)"
port="${port##*:}"
ready=0
for _ in $(seq 30); do
    if ssh "${ssh_opts[@]}" -p "$port" admin@127.0.0.1 true 2>/dev/null; then
        ready=1
        break
    fi
    sleep 1
done
[ "$ready" = 1 ] || { docker logs "$NAME-closed" >&2; fail "admin refused outside ALLOWED_IP"; }
if echo ls | sftp "${sftp_opts[@]}" -P "$port" -b - std@127.0.0.1 >/dev/null 2>&1; then
    fail "std logged in from outside ALLOWED_IP"
fi
pass "std is refused outside ALLOWED_IP"

echo "all smoke tests passed"
