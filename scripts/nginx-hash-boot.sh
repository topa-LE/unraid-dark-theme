#!/usr/bin/env bash
#
# Unraid Nginx Hash Optimization Boot Helper
# Independent, opt-in startup integration.
#
set -Eeuo pipefail
umask 077
export LC_ALL=C

VERSION="1.0.0"
BASE="/boot/config/custom/nginx-hash-optimize"
UTILITY="$BASE/nginx-hash-optimize.sh"
MANIFEST="$BASE/utility.sha256"
EXPECTED="10d90a69c585fdfb52aadc0bd8155d21f14957a9dfcbdee8bc4eea4ba77d2686"
PIDFILE="/var/run/nginx.pid"
WAIT_SECONDS=180
TAG="nginx-hash-boot"

usage() {
    cat <<'HELP'
Unraid Nginx Hash Optimization Boot Helper v1.0.0

Usage:
  nginx-hash-boot.sh --run
  nginx-hash-boot.sh --help
  nginx-hash-boot.sh --version

Waits for Nginx and the local WebGUI before invoking
the verified Nginx Hash Optimization Utility.

The helper does not download files, install boot hooks,
or modify the vendor Nginx configuration template.

Run asynchronously from an explicitly installed boot hook.
HELP
}

case "${1:---help}" in
    --help|-h)
        [[ "$#" -le 1 ]] || exit 2
        usage
        exit 0
        ;;
    --version)
        [[ "$#" == 1 ]] || exit 2
        echo "$VERSION"
        exit 0
        ;;
    --run)
        [[ "$#" == 1 ]] || exit 2
        ;;
    *)
        echo "[FAIL] Invalid argument" >&2
        exit 2
        ;;
esac

fail() {
    echo "[FAIL] $*" >&2
    exit 1
}

[[ "$(id -u)" == 0 ]] || fail "Root required"
[[ -s /etc/unraid-version ]] || fail "Unraid required"

for cmd in mountpoint flock sha256sum mktemp \
    nginx timeout curl logger awk ps tee; do
    command -v "$cmd" >/dev/null ||
        fail "Missing command: $cmd"
done

mountpoint -q /boot || fail "Flash device not mounted"

exec 9>/run/nginx-hash-boot.lock

flock -n 9 || fail "Another boot helper is running"

STAMP="$(date +%Y%m%d-%H%M%S)"
LOGDIR="$(mktemp -d "/tmp/nginx-hash-boot-$STAMP.XXXXXXXX")"
LOGFILE="$LOGDIR/boot.log"

exec 3>&1
exec > >(tee -a "$LOGFILE" >&3) 2>&1

SUCCESS=0

finish() {
    local rc=$?
    trap - EXIT
    set +e

    if [[ "$SUCCESS" == 1 && "$rc" == 0 ]]; then
        echo "[PASS] Boot helper completed"
        logger -t "$TAG" \
            "Completed successfully; log: $LOGFILE"
    else
        echo "[FAIL] Boot helper did not complete"
        logger -t "$TAG" \
            "Failed with exit $rc; log: $LOGFILE"
        rc=1
    fi

    echo "Log: $LOGFILE"
    exit "$rc"
}

trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

echo "===== NGINX HASH BOOT HELPER ====="
echo "Version: $VERSION"
echo "Host: $(hostname -s)"
echo "Date: $(date '+%F %T %Z')"

echo "[1/3] Verifying installed utility"

[[ -d "$BASE" && ! -L "$BASE" ]] ||
    fail "Invalid installation directory"

[[ -f "$UTILITY" && ! -L "$UTILITY" ]] ||
    fail "Utility missing or invalid"

[[ -f "$MANIFEST" && ! -L "$MANIFEST" ]] ||
    fail "Checksum manifest missing or invalid"

# Require an exact, single-entry release manifest.
EXPECTED_MANIFEST="$EXPECTED  nginx-hash-optimize.sh"

[[ "$(cat "$MANIFEST")" == "$EXPECTED_MANIFEST" ]] ||
    fail "Unexpected release manifest"

printf '%s  %s\n' "$EXPECTED" "$UTILITY" |
    sha256sum -c - ||
    fail "Utility checksum mismatch"

[[ "$(bash "$UTILITY" --version)" == "1.0.3" ]] ||
    fail "Unexpected utility version"

echo "[PASS] Installed utility verified"

echo "[2/3] Waiting for Nginx and WebGUI"

ready() {
    local master
    local processes
    local code
    local url

    [[ -s "$PIDFILE" ]] || return 1

    master="$(cat "$PIDFILE")" || return 1
    [[ "$master" =~ ^[1-9][0-9]*$ ]] || return 1
    kill -0 "$master" 2>/dev/null || return 1

    processes="$(ps -eo pid,ppid,args)" || return 1

    printf '%s\n' "$processes" |
        awk -v master="$master" '
            $1 == master &&
            /nginx: master process/ {found=1}
            END {exit !found}
        ' || return 1

    printf '%s\n' "$processes" |
        awk -v master="$master" '
            $2 == master &&
            /nginx: worker process/ &&
            !/shutting down/ {found=1}
            END {exit !found}
        ' || return 1

    for url in http://127.0.0.1/ https://127.0.0.1/; do
        if code="$(curl -ksS \
            --connect-timeout 2 \
            --max-time 3 \
            -o /dev/null \
            -w '%{http_code}' \
            "$url" 2>/dev/null)" &&
            [[ "$code" =~ ^[234][0-9][0-9]$ ]]; then

            return 0
        fi
    done

    return 1
}

START="$SECONDS"
READY=0

while (( SECONDS - START < WAIT_SECONDS )); do
    if ready; then
        READY=1
        break
    fi

    echo "[WAIT] Nginx readiness: $((SECONDS - START))s"
    sleep 3
done

[[ "$READY" == 1 ]] ||
    fail "Nginx readiness timeout; no optimization attempted"

echo "[PASS] Nginx and WebGUI ready"

echo "[3/3] Running verified optimization utility"

# Recheck the release immediately before execution.
printf '%s  %s\n' "$EXPECTED" "$UTILITY" |
    sha256sum -c - ||
    fail "Utility changed during startup"

if ! timeout -k 30s 600s \
    bash "$UTILITY" --apply; then
    fail "Optimization utility returned an error"
fi

echo "[PASS] Optimization utility completed"

SUCCESS=1
