#!/usr/bin/env bash
# Unraid Nginx Hash Optimization Utility
# Standalone companion utility for unraid-dark-theme.

set -Eeuo pipefail
umask 077
export LC_ALL=C

VERSION="1.0.3"
CONF="/etc/nginx/nginx.conf"
STATE_ROOT="/boot/config/custom/nginx-hash-optimize"
WARNING="could not build optimal variables_hash"
MODE="${1:---check}"

usage() {
    cat <<'HELP'
Unraid Nginx Hash Optimization Utility v1.0.3

Usage:
  nginx-hash-optimize.sh --check
  nginx-hash-optimize.sh --apply
  nginx-hash-optimize.sh --rollback
  nginx-hash-optimize.sh --version
  nginx-hash-optimize.sh --help

Default: --check

Check:
  Inspect the current configuration without activating changes.

Apply:
  Test variables_hash_max_size 2048 and activate it only
  if the original hash warning is present and the candidate
  passes validation. Preserve the vendor template.

Rollback:
  Restore the configuration saved by the latest successful
  application during the current boot, provided the active
  file has not changed. Previous boot backups are retained.

Failed apply operations retain their recovery records.
A verified automatic rollback archives the failed transaction
so a new apply can be attempted during the same boot.

This utility does not install an automatic boot hook.
HELP
}

fail() {
    echo "[FAIL] $*" >&2
    exit 1
}

[[ "$#" -le 1 ]] || fail "Too many arguments"

case "$MODE" in
    --help|-h)
        usage
        exit 0
        ;;
    --version)
        echo "$VERSION"
        exit 0
        ;;
    --check|--apply|--rollback)
        ;;
    *)
        fail "Unknown argument: $MODE"
        ;;
esac

[[ "$(id -u)" == 0 ]] || fail "Root required"
[[ -s /etc/unraid-version ]] || fail "Unraid required"
mountpoint -q /boot || fail "Flash device not mounted"
[[ -f "$CONF" && ! -L "$CONF" ]] \
    || fail "Unexpected configuration file"

for CMD in nginx timeout flock sha256sum awk grep \
           mktemp cp mv cmp curl sync; do
    command -v "$CMD" >/dev/null \
        || fail "Required command missing: $CMD"
done

exec 9>/run/nginx-hash-optimize.lock
command -v stat >/dev/null || fail "Missing command: stat"
flock -n 9 || fail "Another utility instance is running"

# Never restore configuration from an earlier boot.
BOOT_ID="$(cat /proc/sys/kernel/random/boot_id)" \
    || fail "Unable to determine current boot ID"

[[ "$BOOT_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] \
    || fail "Invalid boot ID"

STATE="$STATE_ROOT/$BOOT_ID"

[[ ! -L "$STATE_ROOT" && ! -L "$STATE" ]] \
    || fail "Unexpected symbolic link in rollback state"

STAMP="$(date +%Y%m%d-%H%M%S)"
LOGDIR="$(mktemp -d "/tmp/nginx-hash-optimize-$STAMP.XXXXXXXX")"
LOG="$LOGDIR/utility.log"

exec 3>&1
exec > >(tee -a "$LOG" >&3) 2>&1

CANDIDATE=""
RECOVERY=""
CHANGED=0
SUCCESS=0
STATE_CREATED=0

say() {
    printf '%s\n' "$*"
}

test_config() {
    timeout -k 5s 60s nginx -t "$@"
}

reload_nginx() {
    timeout -k 5s 60s nginx -s reload
}

http_probe() {
    curl --silent --show-error --insecure \
        --connect-timeout 5 --max-time 15 \
        --output /dev/null --write-out '%{http_code}' \
        "$1"
}

select_probe() {
    local url code

    for url in http://127.0.0.1/ https://127.0.0.1/; do
        if code="$(http_probe "$url" 2>/dev/null)" &&
           [[ "$code" =~ ^[234][0-9][0-9]$ ]]; then
            PROBE_URL="$url"
            PROBE_CODE="$code"
            return 0
        fi
    done

    return 1
}

replace_config() {
    local src="$1"
    local temp
    local expected_metadata
    local actual_metadata

    [[ -f "$CONF" && ! -L "$CONF" ]] || return 1
    [[ -f "$src" && ! -L "$src" ]] || return 1

    expected_metadata="$(stat -c '%a:%u:%g' "$CONF")" \
        || return 1

    temp="$(mktemp "${CONF%/*}/.hash-replace.XXXXXXXX")" \
        || return 1

    # Keep temporary content private until it is complete.
    # Preserve active metadata rather than backup metadata.
    if ! cp -- "$src" "$temp" ||
       ! cmp -s "$src" "$temp" ||
       ! cp --attributes-only --preserve=mode,ownership \
            -- "$CONF" "$temp"; then
        rm -f -- "$temp"
        return 1
    fi

    actual_metadata="$(stat -c '%a:%u:%g' "$temp")" || {
        rm -f -- "$temp"
        return 1
    }

    if [[ "$actual_metadata" != "$expected_metadata" ]] ||
       ! cmp -s "$src" "$temp" ||
       [[ -L "$CONF" ]] ||
       [[ "$(stat -c '%a:%u:%g' "$CONF")" != "$expected_metadata" ]]; then
        rm -f -- "$temp"
        return 1
    fi

    # The temporary file resides on the same filesystem.
    if ! mv -fT -- "$temp" "$CONF"; then
        rm -f -- "$temp"
        return 1
    fi

    [[ "$(stat -c '%a:%u:%g' "$CONF")" == "$expected_metadata" ]] &&
        cmp -s "$src" "$CONF"
}

cleanup() {
    local rc=$?
    trap - EXIT
    set +e

    if [[ "$CHANGED" == 1 && "$SUCCESS" != 1 ]]; then
        say "[ROLLBACK] Restoring pre-operation configuration"

        if replace_config "$RECOVERY" &&
           cmp -s "$RECOVERY" "$CONF" &&
           test_config &&
           reload_nginx &&
           sleep 2 &&
           [[ "$(http_probe "$PROBE_URL")" == "$PROBE_CODE" ]]; then

            say "[PASS] Previous configuration restored"
            say "[PASS] WebGUI baseline restored"

            # Archive only state created by this failed apply.
            # Never archive an existing rollback transaction.
            if [[ "$MODE" == "--apply" &&
                  "$STATE_CREATED" == 1 ]]; then

                local archive

                archive="$STATE.failed.$STAMP.${LOGDIR##*.}"

                if [[ ! -e "$archive" && ! -L "$archive" ]] &&
                   mv -T -- "$STATE" "$archive"; then

                    say "[PASS] Failed activation state archived"
                    say "Archived state: $archive"
                    say "[INFO] A new apply is permitted"
                else
                    say "[FAIL] Recovery state archive failed"
                    say "Recovery state: $STATE"
                    rc=1
                fi
            fi
        else
            say "[FAIL] Automatic rollback failed"
            say "[INFO] Recovery state retained for manual review"
            say "Recovery file: $RECOVERY"
            rc=1
        fi
    fi

    [[ -z "$CANDIDATE" ]] || rm -f -- "$CANDIDATE"

    say "Log directory: $LOGDIR"
    say "Log: $LOG"

    exit "$rc"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

say "===== NGINX HASH OPTIMIZATION ====="
say "Version: $VERSION"
say "Mode: $MODE"
say "Host: $(hostname -s)"
say "Boot ID: $BOOT_ID"
nginx -v 2>&1

if [[ "$MODE" == "--rollback" ]]; then
    [[ -s "$STATE/original.conf" &&
       -s "$STATE/original.sha256" &&
       -s "$STATE/applied.sha256" ]] \
        || fail "No complete rollback state available"

    (
        cd "$STATE"
        sha256sum -c original.sha256
    ) || fail "Rollback backup checksum mismatch"

    sha256sum -c "$STATE/applied.sha256" \
        || fail "Active configuration changed since application"

    select_probe || fail "WebGUI baseline unavailable"

    RECOVERY="$LOGDIR/before-rollback.conf"
    cp -p "$CONF" "$RECOVERY"

    CANDIDATE="$(mktemp /etc/nginx/.hash-test.XXXXXXXX)"
    cp "$STATE/original.conf" "$CANDIDATE"

    test_config -c "$CANDIDATE" \
        || fail "Saved configuration no longer valid"

    CHANGED=1
    replace_config "$STATE/original.conf" \
        || fail "Configuration restore failed"

    test_config || fail "Restored configuration invalid"
    reload_nginx || fail "Reload failed"

    sleep 2

    [[ "$(http_probe "$PROBE_URL")" == "$PROBE_CODE" ]] \
        || fail "WebGUI response changed"

    # Archive completed rollback state. A subsequent apply
    # during this boot can then create a fresh backup.
    ARCHIVE="$STATE.rolled-back.$STAMP"

    [[ ! -e "$ARCHIVE" && ! -L "$ARCHIVE" ]] \
        || fail "Rollback archive already exists"

    mv -T -- "$STATE" "$ARCHIVE" \
        || fail "Unable to archive completed rollback state"

    SUCCESS=1

    say "Archived rollback state: $ARCHIVE"
    say "[PASS] Original configuration restored"
    say "[INFO] Original hash warning may return"
    exit 0
fi

say "[1/4] Checking current configuration"

test_config > "$LOGDIR/baseline.log" 2>&1 \
    || fail "Current configuration invalid"

cat "$LOGDIR/baseline.log"

if ! grep -Fq "$WARNING" "$LOGDIR/baseline.log"; then
    say "[PASS] Target warning absent; no changes required"
    SUCCESS=1
    exit 0
fi

say "[2/4] Checking existing directives"

timeout -k 5s 60s nginx -T \
    > "$LOGDIR/effective.conf" 2>&1 \
    || fail "Unable to inspect effective configuration"

if grep -Eq \
    '^[[:space:]]*variables_hash_(max_size|bucket_size)[[:space:]]' \
    "$LOGDIR/effective.conf"; then
    fail "Explicit hash configuration exists; manual review required"
fi

RECOVERY="$LOGDIR/original.conf"
cp -p "$CONF" "$RECOVERY"

say "[3/4] Testing optimized configuration"

# Keep the candidate beside nginx.conf so relative
# include paths resolve exactly as in the active file.
CANDIDATE="$(mktemp /etc/nginx/.hash-test.XXXXXXXX)"

awk '
    /^[[:space:]]*http[[:space:]]*\{/ {
        print
        print "    variables_hash_max_size 2048;"
        inserted++
        next
    }
    { print }
    END {
        if (inserted != 1) exit 1
    }
' "$RECOVERY" > "$CANDIDATE" \
    || fail "Unique HTTP context not found"

test_config -c "$CANDIDATE" \
    > "$LOGDIR/candidate.log" 2>&1 \
    || fail "Candidate configuration invalid"

cat "$LOGDIR/candidate.log"

if grep -Eq '\[(warn|error|crit|alert|emerg)\]' \
    "$LOGDIR/candidate.log"; then
    fail "Candidate contains warnings or errors"
fi

say "[PASS] Warning-free candidate verified"

if [[ "$MODE" == "--check" ]]; then
    say "[PASS] Check complete; no configuration changed"
    SUCCESS=1
    exit 0
fi

say "[4/4] Backing up and applying configuration"

select_probe || fail "WebGUI baseline unavailable"

cmp -s "$RECOVERY" "$CONF" \
    || fail "Configuration changed during validation"

# Preserve previous rollback state rather than
# silently overwriting an existing backup.
if [[ -e "$STATE" ]]; then
    fail "Existing state for current boot requires manual review"
fi

mkdir -p "$(dirname "$STATE")"
mkdir "$STATE"
STATE_CREATED=1

cp "$RECOVERY" "$STATE/original.conf"

(
    cd "$STATE"
    sha256sum original.conf > original.sha256
    sha256sum -c original.sha256
) || fail "Persistent backup verification failed"

sync

CHANGED=1
replace_config "$CANDIDATE" \
    || fail "Configuration activation failed"

test_config > "$LOGDIR/activated.log" 2>&1 \
    || fail "Activated configuration invalid"

if grep -Eq '\[(warn|error|crit|alert|emerg)\]' \
    "$LOGDIR/activated.log"; then
    fail "Activated configuration contains warnings"
fi

reload_nginx || fail "Nginx reload failed"

sleep 2

[[ "$(http_probe "$PROBE_URL")" == "$PROBE_CODE" ]] \
    || fail "WebGUI response changed after reload"

sha256sum "$CONF" > "$STATE/applied.sha256"

sync

SUCCESS=1

say "[PASS] Optimization activated"
say "variables_hash_max_size: 2048"
say "WebGUI HTTP status: $PROBE_CODE"
say "Rollback directory: $STATE"
say "[INFO] Vendor template unchanged"
say "[INFO] No automatic boot hook installed"
