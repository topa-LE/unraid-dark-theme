#!/bin/bash
set -Eeuo pipefail
umask 077
export LC_ALL=C

VERSION="1.1.0"
TARGET="/boot/config/custom-css/topa-LE"
LAYOUT="/usr/local/emhttp/plugins/dynamix/include/DefaultPageLayout.php"
LOGIN="/usr/local/emhttp/plugins/dynamix/include/.login.php"
BOOT_PAGE="/usr/local/emhttp/plugins/dynamix/include/Boot.php"

fail() {
    printf '[FAIL] %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'HELP'
topa-LE Theme Integrity Utility v1.1.0

Usage:
  theme-integrity.sh --export REPOSITORY COMMIT DESTINATION
  theme-integrity.sh --check RELEASE_DIRECTORY
  theme-integrity.sh --check-tree RELEASE_DIRECTORY TARGET
  theme-integrity.sh --fingerprint RELEASE_DIRECTORY
  theme-integrity.sh --sync RELEASE_DIRECTORY FINGERPRINT
  theme-integrity.sh --rollback RECOVERY_DIRECTORY
  theme-integrity.sh --status
  theme-integrity.sh --sync-tree RELEASE_DIRECTORY TARGET FINGERPRINT
  theme-integrity.sh --rollback-tree TARGET RECOVERY_DIRECTORY
  theme-integrity.sh --runtime
  theme-integrity.sh --version
  theme-integrity.sh --help

Export creates a commit-pinned release from Git objects.
Check verifies the release and compares managed theme files.
Runtime checks the existing WebGUI integration.
Check-tree supports offline validation of a test directory.

Sync requires an independently approved release fingerprint.
Existing installations are backed up before replacement.
Runtime hooks are checked separately and never rewritten.
No automatic downloads or automatic updates.
HELP
}

managed_path() {
    case "$1" in
        VERSION|css/*.css|fonts/*|\
        js/array-operation.js|js/system-stats.js|\
        js/font-switcher.js|js/theme-switcher.js|\
        js/language-switch-fix.js|js/pagemap.js|\
        img/topa-le-avatar-login.png|login/login-theme.css|\
        scripts/apply.sh|scripts/install.sh|\
        scripts/update.sh|scripts/uninstall.sh|\
        scripts/lib/i18n.sh)
            return 0 ;;
        *) return 1 ;;
    esac
}

safe_path() {
    local path="$1"
    [[ "$path" =~ ^[A-Za-z0-9._/-]+$ ]] &&
    [[ "$path" != /* && "$path" != */ ]] &&
    [[ "/$path/" != *"/../"* ]] &&
    [[ "/$path/" != *"/./"* ]] &&
    [[ "$path" != *//* ]]
}

regular_tree_file() {
    local base="$1" path="$2" part
    local -a parts

    [[ -d "$base" && ! -L "$base" ]] || return 1

    IFS=/ read -r -a parts <<< "$path"

    for part in "${parts[@]}"; do
        base="$base/$part"
        [[ ! -L "$base" ]] || return 1
    done

    [[ -f "$base" ]]
}

require_unraid() {
    [[ $EUID -eq 0 ]] || fail "Root required"
    [[ -s /etc/unraid-version ]] || fail "Unraid required"
    mountpoint -q /boot || fail "Boot device not mounted"
}

export_release() (
    local repo="$1" commit="$2" dest="$3"
    local record meta path mode type object count=0
    local stage

    [[ "$commit" =~ ^[0-9a-f]{40}$ ]] ||
        fail "Full Git commit ID required"

    [[ "$(git -C "$repo" rev-parse "$commit^{commit}")" == "$commit" ]] ||
        fail "Invalid commit"

    [[ ! -e "$dest" && ! -L "$dest" ]] ||
        fail "Destination already exists"

    [[ -d "$(dirname "$dest")" ]] ||
        fail "Destination parent missing"

    stage="$(mktemp -d "$(dirname "$dest")/.theme-release.XXXXXX")"
    trap 'rm -rf -- "$stage"' EXIT

    mkdir "$stage/files"

    git -C "$repo" ls-tree -rz "$commit" > "$stage/tree.tmp"

    while IFS= read -r -d '' record; do
        meta="${record%%$'\t'*}"
        path="${record#*$'\t'}"

        managed_path "$path" || continue
        safe_path "$path" || fail "Unsafe path: $path"

        read -r mode type object <<< "$meta"

        [[ "$type" == blob ]] ||
            fail "Unsupported object: $path"

        [[ "$mode" == 100644 || "$mode" == 100755 ]] ||
            fail "Unsupported file mode: $path"

        mkdir -p "$stage/files/$(dirname "$path")"

        git -C "$repo" cat-file blob "$object" \
            > "$stage/files/$path"

        printf '%s\n' "$path" >> "$stage/managed-files.txt"

        count=$((count + 1))
    done < "$stage/tree.tmp"

    rm "$stage/tree.tmp"

    [[ "$count" -gt 0 ]] || fail "Empty release"

    for path in VERSION css/loader.css css/overrides.css \
        js/array-operation.js scripts/apply.sh \
        scripts/install.sh scripts/update.sh \
        scripts/uninstall.sh scripts/lib/i18n.sh \
        login/login-theme.css img/topa-le-avatar-login.png
    do
        [[ -s "$stage/files/$path" ]] ||
            fail "Required release file missing: $path"
    done

    sort -u -o "$stage/managed-files.txt" \
        "$stage/managed-files.txt"

    (
        cd "$stage/files"

        while IFS= read -r path; do
            sha256sum -- "$path"
        done < ../managed-files.txt
    ) > "$stage/release.sha256"

    printf '%s\n' "$commit" > "$stage/COMMIT"

    verify_release "$stage"

    mv -T -- "$stage" "$dest"
    trap - EXIT

    echo "[PASS] Exported commit: $commit"
    echo "[PASS] Managed files: $count"
    echo "Release: $dest"
)

verify_release() {
    local release="$1" line hash path commit
    local -a listed=() actual=()

    for path in COMMIT release.sha256 managed-files.txt; do
        regular_tree_file "$release" "$path" ||
            fail "Missing release metadata: $path"
    done

    commit="$(cat "$release/COMMIT")"

    [[ "$commit" =~ ^[0-9a-f]{40}$ ]] ||
        fail "Invalid release commit"

    while IFS= read -r line; do
        [[ "$line" =~ ^([0-9a-f]{64})[[:space:]][[:space:]](.+)$ ]] ||
            fail "Invalid manifest entry"

        hash="${BASH_REMATCH[1]}"
        path="${BASH_REMATCH[2]}"

        safe_path "$path" && managed_path "$path" ||
            fail "Unexpected manifest path: $path"

        regular_tree_file "$release/files" "$path" ||
            fail "Invalid release file: $path"

        listed+=("$path")
    done < "$release/release.sha256"

    [[ "${#listed[@]}" -gt 0 ]] ||
        fail "Empty release manifest"

    mapfile -t actual < "$release/managed-files.txt"

    [[ "$(printf '%s\n' "${listed[@]}")" == \
       "$(printf '%s\n' "${actual[@]}")" ]] ||
        fail "Manifest and inventory differ"

    [[ "$(printf '%s\n' "${listed[@]}" | sort -u | wc -l)" \
       -eq "${#listed[@]}" ]] ||
        fail "Duplicate manifest paths"

    (
        cd "$release/files"
        sha256sum -c --strict --quiet ../release.sha256
    ) || fail "Release checksum mismatch"

    echo "[PASS] Release integrity: ${#listed[@]} files"
}

check_tree() {
    local release="$1" target="$2"
    local line hash path current file
    local good=0 missing=0 changed=0 extra=0
    local -A expected=()

    verify_release "$release"

    [[ -d "$target" && ! -L "$target" ]] ||
        fail "Invalid target directory"

    while IFS= read -r line; do
        hash="${line%% *}"
        path="${line:66}"
        expected["$path"]=1

        if ! regular_tree_file "$target" "$path"; then
            echo "[MISSING/INVALID] $path"
            missing=$((missing + 1))
            continue
        fi

        current="$(sha256sum -- "$target/$path")"
        current="${current%% *}"

        if [[ "$current" == "$hash" ]]; then
            good=$((good + 1))
        else
            echo "[DIFFERENT] $path"
            changed=$((changed + 1))
        fi
    done < "$release/release.sha256"

    # Report unmanaged additions in managed asset directories.
    # Never delete files or inspect installation recovery state.
    for path in css js fonts; do
        [[ -d "$target/$path" && ! -L "$target/$path" ]] ||
            continue

        while IFS= read -r -d '' file; do
            file="${file#"$target"/}"

            if [[ -z "${expected[$file]+present}" ]]; then
                echo "[EXTRA] $file"
                extra=$((extra + 1))
            fi
        done < <(find "$target/$path" \
            \( -type f -o -type l \) -print0)
    done

    echo "Reference commit: $(cat "$release/COMMIT")"
    echo "Matching: $good"
    echo "Missing or invalid: $missing"
    echo "Different: $changed"
    echo "Extra assets: $extra"

    if (( missing + changed + extra > 0 )); then
        fail "Theme integrity mismatch"
    fi

    echo "[PASS] Managed theme files match reference"
}

check_runtime() {
    local file marker count errors=0

    require_unraid

    while IFS='|' read -r file marker; do
        if [[ ! -f "$file" ]]; then
            echo "[FAIL] Runtime file missing: $file"
            errors=$((errors + 1))
            continue
        fi

        count="$(grep -Fc -- "$marker" "$file" || true)"

        if [[ "$count" == 1 ]]; then
            echo "[PASS] $marker"
        else
            echo "[FAIL] Hook count $count: $marker"
            errors=$((errors + 1))
        fi
    done <<HOOKS
$LAYOUT|$TARGET/css/loader.css
$LAYOUT|$TARGET/js/array-operation.js
$LAYOUT|$TARGET/js/system-stats.js
$LAYOUT|$TARGET/js/font-switcher.js
$LAYOUT|$TARGET/js/theme-switcher.js
$LAYOUT|$TARGET/js/language-switch-fix.js
$LAYOUT|$TARGET/js/pagemap.js
$BOOT_PAGE|$TARGET/css/boot.css
$LOGIN|$TARGET/login/login-theme.css
$LOGIN|$TARGET/img/topa-le-avatar-login.png
$LOGIN|class="topa-login-footer-link"
/boot/config/go|bash $TARGET/scripts/apply.sh
/etc/default/ttyd|# topa-LE WebTerminal Theme
/boot/config/plugins/dynamix/dynamix.cfg|tty="17"
/boot/config/plugins/dynamix/dynamix.cfg|theme="black"
HOOKS

    (( errors == 0 )) || fail "Runtime integration mismatch"

    echo "[PASS] Runtime integration markers verified"
}

# Return a fingerprint binding the commit and complete manifest.
release_fingerprint() {
    (
        cd "$1"
        sha256sum COMMIT managed-files.txt release.sha256
    ) | sha256sum | cut -d ' ' -f1
}

verify_pinned_release() {
    local release="$1" pin="$2"

    [[ "$pin" =~ ^[0-9a-f]{64}$ ]] ||
        fail "Expected release fingerprint required"

    verify_release "$release"

    [[ "$(release_fingerprint "$release")" == "$pin" ]] ||
        fail "Release fingerprint mismatch"
}

tree_guard() {
    local tree="$1" invalid

    [[ -d "$tree" && ! -L "$tree" ]] ||
        fail "Invalid tree: $tree"

    invalid="$(find "$tree" ! -type d ! -type f -print -quit)"

    [[ -z "$invalid" ]] ||
        fail "Unsupported tree entry: $invalid"
}

tree_manifest() (
    cd "$1"
    find . -type f -print0 |
        sort -z |
        xargs -0 -r sha256sum
)

tree_inventory() (
    cd "$1"
    find . -printf '%y %P\n' | sort
)

compare_trees() {
    cmp -s <(tree_manifest "$1") <(tree_manifest "$2") &&
    cmp -s <(tree_inventory "$1") <(tree_inventory "$2")
}

installed_status() {
    local target="$1"
    local meta="$target/.theme-integrity"

    [[ -d "$target" && ! -L "$target" ]] ||
        fail "Invalid installation"

    if [[ ! -e "$meta" && ! -L "$meta" ]]; then
        echo "[INFO] Installed commit not recorded"
        return 0
    fi

    regular_tree_file "$target" ".theme-integrity/COMMIT" ||
        fail "Invalid installed commit metadata"

    regular_tree_file "$target" ".theme-integrity/FINGERPRINT" ||
        fail "Invalid installed fingerprint metadata"

    regular_tree_file "$target" ".theme-integrity/release.sha256" ||
        fail "Missing installed manifest"

    regular_tree_file "$target" ".theme-integrity/managed-files.txt" ||
        fail "Missing installed inventory"

    echo "Installed commit: $(cat "$meta/COMMIT")"
    echo "Release fingerprint: $(cat "$meta/FINGERPRINT")"
    echo "[INFO] Recorded metadata; use --check to verify files"
}

# Prepare and validate the replacement before changing the target.
# Recovery directories remain available after successful activation.
sync_tree() (
    local release="$1" target="$2" pin="$3"
    local parent name txn stage path required
    local old_moved=0 activated=0 completed=0
    local lock_fd

    target="$(realpath -s -- "$target")"
    parent="$(dirname "$target")"
    name="$(basename "$target")"

    [[ "$target" != "/" && "$name" != "." ]] ||
        fail "Unsafe target"

    [[ "$(realpath -e "$parent")" == "$parent" ]] ||
        fail "Symbolic parent path rejected"

    tree_guard "$target"
    verify_pinned_release "$release" "$pin"

    exec {lock_fd}>"$parent/.$name.integrity.lock"
    flock -n "$lock_fd" || fail "Another integrity operation is active"

    for required in VERSION css/loader.css css/overrides.css \
        js/array-operation.js scripts/apply.sh \
        scripts/install.sh scripts/update.sh \
        scripts/uninstall.sh scripts/lib/i18n.sh \
        login/login-theme.css img/topa-le-avatar-login.png
    do
        grep -Fxq "$required" "$release/managed-files.txt" ||
            fail "Incomplete release: $required"
    done

    if [[ -e "$target/.theme-integrity" ]]; then
        installed_status "$target"
    fi

    txn="$(mktemp -d "$parent/.$name.recovery.XXXXXXXX")"
    stage="$txn/candidate"

    recover_sync() {
        local rc=$?
        trap - EXIT
        set +e

        if (( completed == 0 )); then
            if (( activated == 1 )); then
                if ! mv -T -- "$target" "$txn/failed-installation"; then
                    echo "[FAIL] Cannot move failed installation"
                    echo "Recovery directory: $txn"
                    exit 1
                fi
            fi

            if (( old_moved == 1 )); then
                if mv -T -- "$txn/original" "$target" &&
                   compare_trees "$target" "$txn/backup"; then
                    sync
                    echo "[PASS] Automatic recovery verified"
                else
                    echo "[FAIL] Automatic recovery incomplete"
                fi
            fi

            echo "Recovery directory: $txn"
        fi

        exit "$rc"
    }

    trap recover_sync EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    echo "[SYNC 1/5] Creating verified backup"

    cp -a -- "$target" "$txn/backup"

    compare_trees "$target" "$txn/backup" ||
        fail "Backup verification failed"

    tree_manifest "$txn/backup" > "$txn/backup.sha256"
    tree_inventory "$txn/backup" > "$txn/backup.inventory"

    printf '%s\n' "$target" > "$txn/TARGET"

    echo "[SYNC 2/5] Preparing replacement"

    cp -a -- "$txn/backup" "$stage"

    while IFS= read -r path; do
        safe_path "$path" && managed_path "$path" ||
            fail "Unsafe managed path: $path"

        mkdir -p -- "$stage/$(dirname "$path")"

        [[ ! -d "$stage/$path" ]] ||
            fail "Directory conflicts with release file: $path"

        cp -- "$release/files/$path" "$stage/$path"

        case "$path" in
            scripts/*.sh)
                chmod 755 "$stage/$path"
                ;;
        esac
    done < "$release/managed-files.txt"

    mkdir -p "$stage/.theme-integrity"

    for path in COMMIT managed-files.txt release.sha256; do
        cp -- "$release/$path" "$stage/.theme-integrity/$path"
    done

    printf '%s\n' "$pin" > "$stage/.theme-integrity/FINGERPRINT"

    echo "[SYNC 3/5] Validating replacement"

    check_tree "$release" "$stage"
    verify_pinned_release "$release" "$pin"

    compare_trees "$target" "$txn/backup" ||
        fail "Installation changed during preparation"

    sync

    echo "[SYNC 4/5] Activating replacement"

    mv -T -- "$target" "$txn/original"
    old_moved=1

    mv -T -- "$stage" "$target"
    activated=1

    echo "[SYNC 5/5] Verifying active installation"

    check_tree "$release" "$target"

    [[ "$(cat "$target/.theme-integrity/COMMIT")" == \
       "$(cat "$release/COMMIT")" ]] ||
        fail "Installed commit mismatch"

    [[ "$(cat "$target/.theme-integrity/FINGERPRINT")" == "$pin" ]] ||
        fail "Installed fingerprint mismatch"

    tree_manifest "$target" > "$txn/installed.sha256"
    tree_inventory "$target" > "$txn/installed.inventory"

    sync

    printf '%s\n' "COMPLETE" > "$txn/STATE"
    sync

    completed=1

    echo "[PASS] Synchronization completed"
    echo "Recovery directory: $txn"
    installed_status "$target"
)

rollback_tree() (
    local target="$1" txn="$2"
    local parent name stage saved
    local moved=0 restored=0 completed=0
    local lock_fd

    target="$(realpath -s -- "$target")"
    txn="$(realpath -s -- "$txn")"

    parent="$(dirname "$target")"
    name="$(basename "$target")"

    [[ "$target" != "/" ]] || fail "Unsafe target"

    [[ "$(realpath -e "$parent")" == "$parent" ]] ||
        fail "Symbolic parent path rejected"

    [[ "$(dirname "$txn")" == "$parent" ]] ||
        fail "Recovery directory outside target parent"

    [[ "$(basename "$txn")" == ".$name.recovery."* ]] ||
        fail "Invalid recovery directory name"

    tree_guard "$target"
    tree_guard "$txn"

    exec {lock_fd}>"$parent/.$name.integrity.lock"
    flock -n "$lock_fd" || fail "Another integrity operation is active"

    [[ "$(cat "$txn/TARGET")" == "$target" ]] ||
        fail "Recovery target mismatch"

    [[ "$(cat "$txn/STATE")" == "COMPLETE" ]] ||
        fail "Recovery state is not eligible"

    echo "[ROLLBACK 1/4] Verifying recovery data"

    cmp -s "$txn/backup.sha256" \
        <(tree_manifest "$txn/backup") ||
        fail "Backup checksum mismatch"

    cmp -s "$txn/backup.inventory" \
        <(tree_inventory "$txn/backup") ||
        fail "Backup inventory mismatch"

    cmp -s "$txn/installed.sha256" \
        <(tree_manifest "$target") ||
        fail "Active installation changed after synchronization"

    cmp -s "$txn/installed.inventory" \
        <(tree_inventory "$target") ||
        fail "Active inventory changed after synchronization"

    stage="$(mktemp -d "$txn/rollback-stage.XXXXXXXX")"
    saved="$stage/current"

    recover_rollback() {
        local rc=$?
        trap - EXIT
        set +e

        if (( completed == 0 && moved == 1 )); then
            if (( restored == 1 )); then
                mv -T -- "$target" "$stage/failed-restore" ||
                    exit 1
            fi

            if mv -T -- "$saved" "$target"; then
                sync
                echo "[PASS] Pre-rollback installation recovered"
            else
                echo "[FAIL] Manual recovery required: $stage"
            fi
        fi

        exit "$rc"
    }

    trap recover_rollback EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    echo "[ROLLBACK 2/4] Preparing original installation"

    cp -a -- "$txn/backup" "$stage/original"

    compare_trees "$txn/backup" "$stage/original" ||
        fail "Rollback preparation failed"

    sync

    echo "[ROLLBACK 3/4] Restoring previous installation"

    mv -T -- "$target" "$saved"
    moved=1

    mv -T -- "$stage/original" "$target"
    restored=1

    echo "[ROLLBACK 4/4] Verifying restored installation"

    compare_trees "$txn/backup" "$target" ||
        fail "Restored installation differs from backup"

    sync

    printf '%s\n' "ROLLED_BACK" > "$txn/STATE"
    sync

    completed=1

    echo "[PASS] Rollback verified"
    echo "Recovery directory retained: $txn"
)

case "${1:---help}" in
    --help|-h)
        usage ;;
    --version)
        echo "$VERSION" ;;
    --export)
        [[ $# -eq 4 ]] || fail "Invalid export arguments"
        export_release "$2" "$3" "$4" ;;
    --check)
        [[ $# -eq 2 ]] || fail "Invalid check arguments"
        require_unraid
        check_tree "$2" "$TARGET" ;;
    --check-tree)
        [[ $# -eq 3 ]] || fail "Invalid check-tree arguments"
        check_tree "$2" "$3" ;;
    --fingerprint)
        [[ $# -eq 2 ]] || fail "Invalid fingerprint arguments"
        verify_release "$2" >&2
        release_fingerprint "$2" ;;
    --sync)
        [[ $# -eq 3 ]] || fail "Invalid sync arguments"
        require_unraid
        check_runtime
        sync_tree "$2" "$TARGET" "$3" ;;
    --rollback)
        [[ $# -eq 2 ]] || fail "Invalid rollback arguments"
        require_unraid
        rollback_tree "$TARGET" "$2" ;;
    --status)
        [[ $# -eq 1 ]] || fail "Invalid status arguments"
        require_unraid
        installed_status "$TARGET" ;;
    --sync-tree)
        [[ $# -eq 4 ]] || fail "Invalid sync-tree arguments"
        [[ $EUID -ne 0 ]] || fail "Offline mode requires non-root"
        sync_tree "$2" "$3" "$4" ;;
    --rollback-tree)
        [[ $# -eq 3 ]] || fail "Invalid rollback-tree arguments"
        [[ $EUID -ne 0 ]] || fail "Offline mode requires non-root"
        rollback_tree "$2" "$3" ;;
    --runtime)
        [[ $# -eq 1 ]] || fail "Invalid runtime arguments"
        check_runtime ;;
    *)
        fail "Unknown argument: $1" ;;
esac
