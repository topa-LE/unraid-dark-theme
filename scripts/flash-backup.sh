#!/usr/bin/env bash
#
# topa-LE Unraid Dark Theme
# Standalone Flash Backup Utility
#
# Creates a complete, verified ZIP backup of the Unraid
# boot device without modifying its existing contents.
#
# This utility does not require the theme to be installed.

set -Eeuo pipefail
umask 077
export LC_ALL=C

VERSION="1.1.0"
REQUESTED_DEST=""
SOURCE="/boot"

usage() {
    cat <<'HELP'
topa-LE Unraid Flash Backup Utility v1.1.0

Usage:
  bash flash-backup.sh
  bash flash-backup.sh --destination /mnt/disk1/flash-backups
  bash flash-backup.sh --help
  bash flash-backup.sh --version

Options:
  -d, --destination PATH
      Use an explicit directory on mounted local storage.

  -h, --help
      Display this help.

  -v, --version
      Display the utility version.

Without a destination, the utility selects a suitable
mounted local array disk or storage pool.

The backup includes the complete /boot directory,
including previous OS files and hidden files.

Each backup is stored in a unique private directory
with its ZIP archive, SHA256 checksum and log files.

All five major backup phases are monitored.
Live status is displayed every five seconds.

Default phase time limits:
  ZIP creation:          30 minutes
  ZIP integrity test:    10 minutes
  SHA256 generation:     10 minutes
  SHA256 verification:   10 minutes
  Storage sync:           5 minutes

A failed or timed-out phase prevents a successful result.

The utility requires root privileges on Unraid.
Do not run it during an OS update or another backup.

Backups contain sensitive configuration and license data.
Store them securely and keep an independent external copy.
HELP
}

fail() {
    echo "[FAIL] $1"
    exit 1
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -v|--version)
            echo "$VERSION"
            exit 0
            ;;
        -d|--destination)
            [ "$#" -ge 2 ] \
                || fail "Destination argument missing"
            REQUESTED_DEST="$2"
            shift 2
            ;;
        *)
            fail "Unknown argument: $1"
            ;;
    esac
done

HOST="$(hostname -s)"
STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="$(mktemp "/tmp/unraid-flash-backup-${STAMP}.XXXXXXXX.log")"

WORKDIR=""
BACKUP=""
CHECKSUM=""
PHASE_PID=""
VERIFIED=0

cleanup() {
    local rc=$?
    trap - EXIT

    if [ -n "$PHASE_PID" ]; then
        kill -TERM "$PHASE_PID" 2>/dev/null || true
        wait "$PHASE_PID" 2>/dev/null || true
    fi

    if [ "$VERIFIED" -ne 1 ] &&
       [ -n "$WORKDIR" ]; then

        [ -z "$BACKUP" ] ||
            rm -f -- "$BACKUP"

        [ -z "$CHECKSUM" ] ||
            rm -f -- "$CHECKSUM"

        rmdir -- "$WORKDIR" 2>/dev/null || true
    fi

    if [ "$rc" -ne 0 ]; then
        echo "[FAIL] FLASH BACKUP NOT COMPLETED"
    fi

    echo "Log: $LOG"
    echo "===== COPY END ====="
    exit "$rc"
}

validate_storage() {
    local path="$1"
    local fs opts free mount_target

    [ -d "$path" ] || return 1
    [ -w "$path" ] || return 1

    mount_target="$(findmnt -n -o TARGET -T "$path")" \
        || return 1

    case "$mount_target" in
        /mnt/*) ;;
        *) return 1 ;;
    esac

    case "$mount_target" in
        /mnt/user|/mnt/user0|/mnt/disks*|\
        /mnt/remotes*|/mnt/rootshare*)
            return 1
            ;;
    esac

    fs="$(findmnt -n -o FSTYPE -T "$path")" \
        || return 1

    case "$fs" in
        xfs|btrfs|zfs|ext4) ;;
        *) return 1 ;;
    esac

    opts="$(findmnt -n -o OPTIONS -T "$path")" \
        || return 1

    [[ ",$opts," == *,rw,* ]] || return 1

    free="$(df -Pk "$path" | awk 'END{print $4}')" \
        || return 1

    [[ "$free" =~ ^[0-9]+$ ]] || return 1
    [ "$free" -gt "$REQUIRED" ] || return 1

    printf '%s\n' "$free"
}

# Run a backup phase with a deadline and live progress.
run_phase() {
    local label="$1"
    local limit="$2"
    local phase_log="$3"
    shift 3

    local started elapsed rc entries

    started=$SECONDS

    echo "[INFO] $label | Time limit: $limit"

    timeout -k 15s "$limit" "$@" \
        > "$phase_log" 2>&1 &

    PHASE_PID=$!

    while kill -0 "$PHASE_PID" 2>/dev/null; do
        elapsed=$((SECONDS - started))

        if [ "$label" = "ZIP creation" ]; then
            entries="$(grep -c 'adding:' \
                "$phase_log" 2>/dev/null || true)"

            echo "[RUNNING] $label | ${elapsed}s | ZIP entries: ${entries:-0}"
        else
            echo "[RUNNING] $label | ${elapsed}s"
        fi

        sleep 5
    done

    rc=0
    wait "$PHASE_PID" || rc=$?
    PHASE_PID=""

    case "$rc" in
        0)
            echo "[PASS] $label completed"
            return 0
            ;;
        124)
            echo "[FAIL] $label exceeded time limit $limit"
            ;;
        137)
            echo "[FAIL] $label forcibly terminated"
            ;;
        *)
            echo "[FAIL] $label failed (exit code $rc)"
            ;;
    esac

    echo "Phase log: $phase_log"
    tail -n 30 "$phase_log" >&2 || true

    return "$rc"
}

run_backup() {
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    local start end duration
    local used target best_free dir free
    local base parent

    start="$(date +%s)"

    echo "===== COPY START ====="
    echo "===== topa-LE UNRAID FLASH BACKUP ====="
    echo "Utility version: $VERSION"
    echo "Host: $HOST"
    echo "Date: $(date '+%Y-%m-%d %H:%M:%S %Z')"

    echo
    echo "[1/6] Safety preflight..."

    [ "$(id -u)" -eq 0 ] \
        || fail "Root privileges required"

    [ -r /etc/unraid-version ] \
        || fail "Unraid operating system not detected"

    OS_VERSION="$(awk -F'"' \
        '/^version=/{print $2; exit}' \
        /etc/unraid-version)"

    [[ "$HOST" =~ ^[A-Za-z0-9._-]+$ ]] \
        || fail "Unsupported hostname"

    [[ "$OS_VERSION" =~ ^[A-Za-z0-9._-]+$ ]] \
        || fail "Invalid Unraid version"

    for cmd in zip unzip sha256sum findmnt mountpoint \
                 df du awk mktemp realpath flock sync pgrep timeout; do
        command -v "$cmd" >/dev/null 2>&1 \
            || fail "Required command missing: $cmd"
    done

    mountpoint -q "$SOURCE" \
        || fail "Boot device not mounted"

    [ -d "$SOURCE/config" ] \
        || fail "Flash configuration directory missing"

    [ -f "$SOURCE/bzimage" ] \
        || fail "Unraid boot image missing"

    exec 9>/run/topa-le-flash-backup.lock

    flock -n 9 \
        || fail "Another utility backup is running"

    if pgrep -af \
        '(^|[ /])(installplg|upgradepkg|flash_backup)([[:space:]]|$)' \
        >/dev/null; then
        fail "Possible update or native backup process active"
    fi

    if [ -d "$SOURCE/unRAIDServer" ]; then
        fail "Update staging directory exists; review before backup"
    fi

    used="$(du -sk "$SOURCE" | awk '{print $1}')"

    [[ "$used" =~ ^[0-9]+$ ]] \
        || fail "Cannot determine flash usage"

    REQUIRED=$((used * 2 + 262144))

    echo "Unraid version: $OS_VERSION"
    echo "Flash device: $(findmnt -n -o SOURCE "$SOURCE")"
    echo "Flash usage: $((used / 1024)) MiB"
    echo "Required free space: $((REQUIRED / 1024)) MiB"

    echo "[PASS] Safety preflight completed"

    echo
    echo "[2/6] Selecting backup destination..."

    if [ -n "$REQUESTED_DEST" ]; then

        [[ "$REQUESTED_DEST" = /mnt/* ]] \
            || fail "Destination must be below /mnt"

        base="$(realpath -m -- "$REQUESTED_DEST")"

        [ "$base" = "${REQUESTED_DEST%/}" ] \
            || fail "Use a canonical destination path"

        parent="$base"

        while [ ! -d "$parent" ]; do
            parent="$(dirname "$parent")"
        done

        free="$(validate_storage "$parent")" \
            || fail "Destination storage unsuitable"

    else

        target=""
        best_free=0

        for dir in /mnt/*; do

            [ -d "$dir" ] || continue
            mountpoint -q "$dir" || continue

            case "$dir" in
                /mnt/user|/mnt/user0|/mnt/disks|\
                /mnt/remotes|/mnt/addons|/mnt/rootshare)
                    continue
                    ;;
            esac

            if free="$(validate_storage "$dir")"; then

                echo "[INFO] $dir | $((free / 1024)) MiB free"

                if [ "$free" -gt "$best_free" ]; then
                    target="$dir"
                    best_free="$free"
                fi
            fi
        done

        [ -n "$target" ] \
            || fail "No suitable mounted storage found"

        base="$target/flash-backups"
    fi

    [ ! -L "$base" ] \
        || fail "Destination is a symbolic link"

    mkdir -p -- "$base" \
        || fail "Cannot create destination directory"

    validate_storage "$base" >/dev/null \
        || fail "Destination validation failed"

    WORKDIR="$(mktemp -d \
        "$base/${HOST}-${STAMP}.XXXXXXXX")" \
        || fail "Cannot create private backup directory"

    chmod 700 "$WORKDIR" \
        || fail "Cannot protect backup directory"

    BACKUP="$WORKDIR/${HOST}-v${OS_VERSION}-flash-${STAMP}.zip"
    CHECKSUM="${BACKUP}.sha256"

    echo "Backup directory: $WORKDIR"
    echo "Archive: $BACKUP"

    echo "[PASS] Backup destination ready"

    echo
    echo "[3/6] Creating complete flash archive..."

    cd "$SOURCE" || fail "Cannot enter flash directory"

    run_phase "ZIP creation" 30m "${LOG}.zip" \
        zip -r -1 "$BACKUP" . \
        || fail "ZIP creation failed"

    [ -s "$BACKUP" ] \
        || fail "Backup archive missing or empty"

    echo "Archive size: $(du -h "$BACKUP" | awk '{print $1}')"
    echo "[PASS] Flash archive created"

    echo
    echo "[4/6] Testing ZIP archive integrity..."

    run_phase "ZIP integrity test" 10m "${LOG}.integrity" \
        unzip -tq "$BACKUP" \
        || fail "ZIP integrity test failed"

    cat "${LOG}.integrity"

    echo "[PASS] ZIP integrity verified"

    echo
    echo "[5/6] Generating and verifying SHA256..."

    cd "$WORKDIR" || fail "Cannot enter backup directory"

    run_phase "SHA256 generation" 10m "${LOG}.sha256" \
        sha256sum "$(basename "$BACKUP")" \
        || fail "SHA256 generation failed"

    cp -- "${LOG}.sha256" "$CHECKSUM" \
        || fail "Cannot save checksum file"

    run_phase "SHA256 verification" 10m "${LOG}.verify" \
        sha256sum -c "$(basename "$CHECKSUM")" \
        || fail "SHA256 verification failed"

    cat "${LOG}.verify"

    chmod 600 "$BACKUP" "$CHECKSUM" \
        || fail "Cannot protect backup files"

    run_phase "Storage synchronization" 5m "${LOG}.sync" \
        sync -f "$BACKUP" "$CHECKSUM" \
        || fail "Storage synchronization failed"

    VERIFIED=1

    echo "[PASS] SHA256 checksum verified"

    echo
    echo "[6/6] Backup summary..."

    end="$(date +%s)"
    duration=$((end - start))

    echo
    echo "===== BACKUP SUMMARY ====="
    echo "Host: $HOST"
    echo "Unraid version: $OS_VERSION"
    echo "Utility version: $VERSION"
    echo "Source: $SOURCE"
    echo "Destination: $WORKDIR"
    echo "Archive: $BACKUP"
    echo "Checksum: $CHECKSUM"
    echo "Size: $(du -h "$BACKUP" | awk '{print $1}')"
    echo "Duration: $((duration / 60))m $((duration % 60))s"

    echo
    echo "===== WEBGUI DOWNLOAD ====="
    echo "Open the Unraid file manager."
    echo "Navigate to: $WORKDIR"
    echo "Download the ZIP and SHA256 files."
    echo "Keep an independent external backup copy."

    echo
    echo "[PASS] FLASH BACKUP COMPLETED"
    echo "[PASS] ZIP INTEGRITY VERIFIED"
    echo "[PASS] SHA256 VERIFIED"
    echo "[PASS] NO EXISTING FLASH FILES MODIFIED"
}

RC=0

# Run in a subshell so the cleanup trap retains the
# backup state and the caller receives the correct status.
set +e
(
    set -Eeuo pipefail
    run_backup
) 2>&1 | tee "$LOG"

PIPE_RESULTS=("${PIPESTATUS[@]}")
RC="${PIPE_RESULTS[0]}"

if [ "${PIPE_RESULTS[1]}" -ne 0 ]; then
    echo "[FAIL] Main log recording failed"
    RC=1
fi

# Persist all phase logs alongside a successful archive.
if [ "$RC" -eq 0 ]; then

    FINAL_DEST="$(sed -n 's/^Destination: //p' \
        "$LOG" | tail -n 1)"

    if [ -n "$FINAL_DEST" ] && [ -d "$FINAL_DEST" ]; then
        if cp -- "$LOG" "$FINAL_DEST/backup.log" &&
           cp -- "${LOG}.zip" "$FINAL_DEST/zip.log" &&
           cp -- "${LOG}.integrity" "$FINAL_DEST/integrity.log" &&
           cp -- "${LOG}.sha256" "$FINAL_DEST/sha256.log" &&
           cp -- "${LOG}.verify" "$FINAL_DEST/verification.log" &&
           cp -- "${LOG}.sync" "$FINAL_DEST/sync.log" &&
           chmod 600 "$FINAL_DEST/backup.log" \
                     "$FINAL_DEST/zip.log" \
                     "$FINAL_DEST/integrity.log" \
                     "$FINAL_DEST/sha256.log" \
                     "$FINAL_DEST/verification.log" \
                     "$FINAL_DEST/sync.log"
        then
            echo "[PASS] All phase logs saved"
        else
            echo "[WARN] Cannot persist all backup logs"
        fi
    fi
fi

exit "$RC"
