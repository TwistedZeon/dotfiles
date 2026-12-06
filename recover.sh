#!/usr/bin/env bash
set -Eeuo pipefail

# Personal ZeonOS recovery installer for the existing desktop ZFS installation.
# This script reinstalls NixOS into an existing zroot pool; it does not create
# or destroy the pool. Optional EFI and /nix formatting are explicitly confirmed.

readonly REPO="github:TwistedZeon/dotfiles"
readonly DEFAULT_REVISION="master"
readonly HOST="desktop"
readonly POOL="zroot"
readonly TARGET="/mnt"
readonly ZFS_DEVNODES="/dev/disk/by-partuuid"

TARGET_HOST_ID=""
REVISION=""
FLAKE_REF=""
BOOTDISK=""
POOL_VDEV=""
POOL_DISK=""
POOL_IMPORTED_BY_SCRIPT=0
MOUNT_TREE_CREATED=0
INSTALL_COMPLETED=0
DESTRUCTIVE_CHANGE_STARTED=0
REFORMAT_EFI=0
RECREATE_NIX=0

log()  { printf '\n==> %s\n' "$*"; }
warn() { printf '\n[WARNING] %s\n' "$*" >&2; }
die()  { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }

run_root() {
    if (( EUID == 0 )); then
        "$@"
    else
        sudo "$@"
    fi
}

ask_yes_no_default_no() {
    local prompt="$1" answer
    while true; do
        read -r -p "$prompt [y/N]: " answer || die "Input ended while waiting for an answer."
        case "${answer,,}" in
            y|yes) REPLY="y"; return 0 ;;
            n|no|"") REPLY="n"; return 0 ;;
            *) echo "Please answer yes or no." ;;
        esac
    done
}

flake_eval_raw() {
    nix eval --raw \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0 "$1"
}

pool_is_imported() {
    run_root zpool list -H -o name 2>/dev/null | grep -Fxq "$POOL"
}

cleanup() {
    local status=$? cleanup_failed=0 mounts_remaining=0
    trap - EXIT INT TERM
    set +e

    # nixos-install may add bind mounts below /mnt. Unmount the entire tree,
    # but only when this script successfully mounted the target root.
    if (( MOUNT_TREE_CREATED )); then
        if mountpoint -q "$TARGET"; then
            if run_root umount --recursive "$TARGET"; then
                echo "Unmounted the recovery installation tree."
            else
                warn "Could not completely unmount $TARGET."
                cleanup_failed=1
            fi
        fi
        if findmnt -rn -o TARGET | grep -Eq '^/mnt(/|$)'; then
            mounts_remaining=1
            cleanup_failed=1
        fi
    fi

    # Never export a pool while one of the recovery mounts remains active.
    # Also never export a pool that was already imported before this script ran.
    if (( POOL_IMPORTED_BY_SCRIPT )); then
        if (( mounts_remaining )); then
            warn "$POOL remains imported because mounts below $TARGET are still active."
        elif pool_is_imported; then
            if run_root zpool export "$POOL"; then
                echo "Exported $POOL."
            else
                warn "Could not export $POOL; it remains imported."
                cleanup_failed=1
            fi
        fi
    fi

    if (( cleanup_failed )); then
        warn "Automatic cleanup was incomplete. Inspect mounts and 'zpool status' before rebooting or retrying."
        (( status != 0 )) || status=1
    fi

    if (( INSTALL_COMPLETED && cleanup_failed )); then
        warn "NixOS recovery installation completed, but cleanup did not. Do not reboot until the remaining mounts/pool state have been checked."
    elif (( status != 0 )); then
        if (( DESTRUCTIVE_CHANGE_STARTED )); then
            warn "Recovery stopped after an explicitly confirmed EFI or /nix change, or during NixOS installation. Cleanup cannot undo those changes. Your other ZFS datasets were not intentionally destroyed."
        else
            warn "Recovery stopped before any requested EFI or /nix formatting. Existing datasets were not intentionally modified."
        fi
    elif (( INSTALL_COMPLETED )); then
        echo
        echo "Recovery installation completed. Recovery mounts were cleaned up."
        if (( POOL_IMPORTED_BY_SCRIPT )); then
            echo "The ZFS pool was exported; it is now safe to reboot."
        else
            echo "$POOL was already imported before this script ran and was left imported."
        fi
    else
        echo "Recovery script exited without completing an installation."
    fi

    exit "$status"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

check_dependencies() {
    local name
    local -a required=(
        awk basename blkid findmnt grep lsblk mkfs.fat mkdir mktemp mount mountpoint
        nix nixos-install readlink rm tail tee umount udevadm xargs zfs zpool modprobe
    )
    (( EUID == 0 )) || required+=(sudo)

    for name in "${required[@]}"; do
        command -v "$name" >/dev/null 2>&1 || die "Required command not found: $name"
    done

    [[ -d /sys/firmware/efi ]] \
        || die "The live environment was not booted in UEFI mode. Boot the recovery ISO using UEFI to repair Limine."
    [[ -d "$ZFS_DEVNODES" ]] \
        || die "ZFS device directory is missing: $ZFS_DEVNODES"

    (( EUID == 0 )) || sudo -v

    if findmnt -rn -o TARGET | grep -Eq '^/mnt(/|$)'; then
        die "There are already mounts at or below $TARGET. Inspect and unmount them before starting recovery."
    fi
}

validate_flake() {
    local drv_path actual swap_device encryption_credentials
    local -a filesystem_checks=(
        '"/"|zroot/root'
        '"/nix"|zroot/nix'
        '"/tmp"|zroot/tmp'
        '"/persist"|zroot/persist'
        '"/cache"|zroot/cache'
        '"/boot"|/dev/disk/by-label/NIXBOOT'
    )

    FLAKE_REF="${REPO}/${REVISION}"
    log "Validating the desktop flake before changing the existing installation"
    printf 'Repository: %s\nRevision:   %s\nHost:       %s\n' "$REPO" "$REVISION" "$HOST"

    drv_path="$(flake_eval_raw "${FLAKE_REF}#nixosConfigurations.${HOST}.config.system.build.toplevel.drvPath")" \
        || die "Could not evaluate the desktop configuration. No EFI or ZFS dataset formatting has occurred."
    [[ "$drv_path" == /nix/store/*.drv ]] || die "Unexpected system derivation returned: $drv_path"

    actual="$(flake_eval_raw "${FLAKE_REF}#nixosConfigurations.${HOST}.config.boot.zfs.devNodes")"
    [[ "$actual" == "$ZFS_DEVNODES" ]] \
        || die "Desktop ZFS devNodes is '$actual'; recovery expects '$ZFS_DEVNODES'."

    for entry in "${filesystem_checks[@]}"; do
        local mount_path expected
        IFS='|' read -r mount_path expected <<< "$entry"
        actual="$(flake_eval_raw "${FLAKE_REF}#nixosConfigurations.${HOST}.config.fileSystems.${mount_path}.device")"
        [[ "$actual" == "$expected" ]] \
            || die "Desktop filesystem $mount_path uses '$actual'; expected '$expected'."
    done

    swap_device="$(nix eval --raw --apply 'swap: (builtins.head swap).device' \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0 \
        "${FLAKE_REF}#nixosConfigurations.${HOST}.config.swapDevices")"
    [[ "$swap_device" == "/dev/disk/by-label/SWAP" ]] \
        || die "Desktop swap device is '$swap_device'; expected /dev/disk/by-label/SWAP."

    TARGET_HOST_ID="$(flake_eval_raw "${FLAKE_REF}#nixosConfigurations.${HOST}.config.networking.hostId")"
    [[ "$TARGET_HOST_ID" =~ ^[[:xdigit:]]{8}$ && "$TARGET_HOST_ID" != "00000000" ]] \
        || die "Desktop networking.hostId must be a non-zero, 8-digit hexadecimal value; got '$TARGET_HOST_ID'."

    encryption_credentials="$(nix eval --json \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0 \
        "${FLAKE_REF}#nixosConfigurations.${HOST}.config.boot.zfs.requestEncryptionCredentials")"
    [[ "$encryption_credentials" == true ]] \
        || die "The desktop configuration does not enable boot.zfs.requestEncryptionCredentials."

    printf '  System derivation: %s\n  ZFS device path:  %s\n  Host ID:          %s\n  Swap device:      %s\n' \
        "$drv_path" "$ZFS_DEVNODES" "$TARGET_HOST_ID" "$swap_device"
    echo "  Filesystem layout: matches the existing ZeonOS ZFS layout"
}

set_live_host_id() {
    local parameter="/sys/module/spl/parameters/spl_hostid"
    local expected_hostid actual_hostid

    expected_hostid=$((16#$TARGET_HOST_ID))
    log "Setting the live environment to the desktop's ZFS host ID"

    if [[ -e "$parameter" ]]; then
        printf '0x%s\n' "$TARGET_HOST_ID" | run_root tee "$parameter" >/dev/null \
            || die "Could not update the loaded SPL host ID parameter."
    else
        run_root modprobe spl "spl_hostid=0x${TARGET_HOST_ID}" \
            || die "Could not load SPL with the desktop host ID."
    fi

    [[ -r "$parameter" ]] || die "The SPL host ID parameter is unavailable after configuration."
    actual_hostid="$(< "$parameter")"
    if [[ "$actual_hostid" == 0x* || "$actual_hostid" == 0X* ]]; then
        actual_hostid=$((actual_hostid))
    fi
    if [[ ! "$actual_hostid" =~ ^[0-9]+$ ]]; then
        die "The active SPL host ID is not a valid decimal value."
    fi
    if (( actual_hostid != expected_hostid )); then
        die "The active SPL host ID does not match the desktop configuration."
    fi

    echo "Verified SPL host ID: $TARGET_HOST_ID"
}

import_pool() {
    local import_log import_status force_answer
    import_log="$(mktemp /tmp/zeonos-zpool-import.XXXXXX)"

    if pool_is_imported; then
        log "$POOL is already imported in this live environment"
        POOL_IMPORTED_BY_SCRIPT=0
        rm -f "$import_log"
        return 0
    fi

    log "Importing the existing $POOL pool and unlocking encrypted datasets"
    set +e
    run_root zpool import -N -d "$ZFS_DEVNODES" "$POOL" 2>&1 | tee "$import_log"
    import_status=${PIPESTATUS[0]}
    set -e

    if (( import_status == 0 )); then
        POOL_IMPORTED_BY_SCRIPT=1
        rm -f "$import_log"
        return 0
    fi

    # A failed key load can occur after the pool has already been imported.
    # Track it so the EXIT cleanup can export it after any mounts are released.
    if pool_is_imported; then
        POOL_IMPORTED_BY_SCRIPT=1
        rm -f "$import_log"
        die "ZFS reports that $POOL became imported even though the import command failed. Inspect the pool and its status before retrying."
    fi

    if grep -Eqi "use .*'-f'.*import|use 'zpool import -f'|was last accessed by|pool may be in use" "$import_log"; then
        warn "ZFS indicates that $POOL may still be marked active on another system. A forced import can corrupt data if another machine is actually using this pool."
        read -r -p "To force the import, type 'FORCE IMPORT $POOL': " force_answer \
            || die "Input ended before forced-import confirmation."
        [[ "$force_answer" == "FORCE IMPORT $POOL" ]] \
            || die "Forced import not confirmed. The pool was not imported."

        if run_root zpool import -f -N -d "$ZFS_DEVNODES" "$POOL"; then
            POOL_IMPORTED_BY_SCRIPT=1
            rm -f "$import_log"
            return 0
        fi
        if pool_is_imported; then
            POOL_IMPORTED_BY_SCRIPT=1
        fi
        rm -f "$import_log"
        die "Forced import failed. No dataset was intentionally destroyed."
    fi

    printf '\nAvailable ZFS pools reported by the devices:\n'
    run_root zpool import -d "$ZFS_DEVNODES" || true
    rm -f "$import_log"
    die "Could not import $POOL normally. The error did not justify offering a forced import."
}

identify_boot_partition() {
    local part_number parent_name boot_label_link resolved_label boot_label boot_type
    local -a vdevs=()

    log "Identifying the EFI partition on the disk containing $POOL"
    mapfile -t vdevs < <(
        run_root zpool status -P -L "$POOL" \
            | awk '$1 ~ /^\/dev\// && $2 ~ /^(ONLINE|DEGRADED|FAULTED|UNAVAIL|OFFLINE)$/ { print $1 }'
    )
    ((${#vdevs[@]} == 1)) \
        || die "Expected one disk-backed ZFS vdev, but found ${#vdevs[@]}. This recovery script expects the single-disk ZeonOS layout."

    POOL_VDEV="$(readlink -f "${vdevs[0]}")"
    [[ -b "$POOL_VDEV" ]] || die "Could not resolve the ZFS vdev to a block device: ${vdevs[0]}"
    part_number="$(lsblk -dnro PARTN "$POOL_VDEV" | xargs)"
    [[ "$part_number" == 1 ]] || die "The zroot vdev is partition '$part_number'; expected partition 1 from the ZeonOS layout."

    parent_name="$(lsblk -dnro PKNAME "$POOL_VDEV" | xargs)"
    [[ -n "$parent_name" ]] || die "Could not identify the whole disk containing $POOL_VDEV."
    POOL_DISK="/dev/${parent_name}"
    [[ "$(lsblk -dnro TYPE "$POOL_DISK")" == disk ]] \
        || die "The parent of $POOL_VDEV is not a whole disk: $POOL_DISK"

    if [[ "$(basename "$POOL_DISK")" =~ [0-9]$ ]]; then
        BOOTDISK="${POOL_DISK}p3"
    else
        BOOTDISK="${POOL_DISK}3"
    fi
    [[ -b "$BOOTDISK" ]] || die "Expected EFI partition 3 does not exist on $POOL_DISK: $BOOTDISK"
    [[ "$(lsblk -dnro PARTN "$BOOTDISK" | xargs)" == 3 ]] \
        || die "$BOOTDISK is not partition 3 of $POOL_DISK."

    boot_label_link="/dev/disk/by-label/NIXBOOT"
    if [[ -e "$boot_label_link" ]]; then
        resolved_label="$(readlink -f "$boot_label_link")"
        [[ "$resolved_label" == "$BOOTDISK" ]] \
            || die "The NIXBOOT label points to '$resolved_label', not the EFI partition associated with $POOL ($BOOTDISK). Resolve the duplicate/misplaced label before recovery."
    fi

    boot_label="$(blkid -s LABEL -o value "$BOOTDISK" 2>/dev/null || true)"
    boot_type="$(blkid -s TYPE -o value "$BOOTDISK" 2>/dev/null || true)"
    printf '  ZFS vdev:      %s\n  Pool disk:     %s\n  EFI partition: %s\n  EFI label:     %s\n  EFI type:      %s\n' \
        "$POOL_VDEV" "$POOL_DISK" "$BOOTDISK" "${boot_label:-<missing>}" "${boot_type:-<missing>}"
}

validate_pool_datasets() {
    local dataset mounted
    local -a required=(root nix tmp persist cache)

    log "Validating existing ZeonOS datasets"
    for dataset in "${required[@]}"; do
        run_root zfs list -H -o name "$POOL/$dataset" >/dev/null \
            || die "Required dataset is missing: $POOL/$dataset. This recovery script will not create or destroy the pool."
        mounted="$(run_root zfs get -H -o value mounted "$POOL/$dataset")"
        [[ "$mounted" == no ]] \
            || die "$POOL/$dataset is already mounted elsewhere. Unmount it before recovery."
        printf '  %s exists and is not mounted\n' "$POOL/$dataset"
    done

    local key_status encryption
    encryption="$(run_root zfs get -H -o value encryption "$POOL")"
    key_status="$(run_root zfs get -H -o value keystatus "$POOL")"
    if [[ "$encryption" != off && "$key_status" != available ]]; then
        log "Unlocking the existing encrypted ZFS pool"
        run_root zfs load-key -r "$POOL"
        key_status="$(run_root zfs get -H -o value keystatus "$POOL")"
    fi
    if [[ "$encryption" != off && "$key_status" != available ]]; then
        die "The $POOL encryption key is not available (keystatus=$key_status). Check the passphrase and retry."
    fi
    printf '  Pool encryption: %s\n  Key status:      %s\n' "$encryption" "$key_status"

    log "Current ZFS pool status"
    run_root zpool status "$POOL"
    local health
    health="$(run_root zpool get -H -o value health "$POOL")"
    [[ "$health" == ONLINE ]] \
        || die "$POOL health is '$health', not ONLINE. Diagnose the pool before reinstalling NixOS."
}

collect_recovery_choices() {
    local confirmation boot_label boot_type
    local -a children=()

    boot_label="$(blkid -s LABEL -o value "$BOOTDISK" 2>/dev/null || true)"
    boot_type="$(blkid -s TYPE -o value "$BOOTDISK" 2>/dev/null || true)"

    echo
    echo "EFI formatting affects only $BOOTDISK on $POOL_DISK."
    echo "It removes the existing EFI filesystem and bootloader files, but does not erase ZFS datasets."
    ask_yes_no_default_no "Reformat the NIXBOOT EFI partition?"
    if [[ "$REPLY" == y ]]; then
        REFORMAT_EFI=1
        if findmnt -rn -S "$BOOTDISK" >/dev/null; then
            die "$BOOTDISK is currently mounted. Unmount it before formatting."
        fi
        read -r -p "To confirm EFI formatting, type 'FORMAT NIXBOOT': " confirmation \
            || die "Input ended before EFI formatting confirmation."
        [[ "$confirmation" == "FORMAT NIXBOOT" ]] || die "EFI formatting was not confirmed."
    elif [[ "$boot_label" != NIXBOOT || "$boot_type" != vfat ]]; then
        die "EFI was not reformatted, but $BOOTDISK is not a vfat filesystem labelled NIXBOOT. Choose EFI reformatting or repair the EFI partition manually."
    else
        echo "Keeping the existing NIXBOOT EFI filesystem."
    fi

    echo
    echo "Recreating $POOL/nix destroys the entire Nix store and all snapshots of that dataset."
    echo "This may also remove child datasets; this script refuses to do that automatically."
    echo "Your $POOL/root dataset and /home/zeon remain untouched."
    ask_yes_no_default_no "Destroy and recreate $POOL/nix?"
    if [[ "$REPLY" == y ]]; then
        RECREATE_NIX=1
        mapfile -t children < <(run_root zfs list -H -o name -r "$POOL/nix" | tail -n +2)
        if ((${#children[@]} > 0)); then
            warn "$POOL/nix contains child datasets. This recovery script will not recursively destroy them."
            printf '  %s\n' "${children[@]}"
            die "Handle these child datasets manually before requesting an /nix reformat. No EFI or /nix changes have been made."
        fi

        [[ "$(run_root zfs get -H -o value mounted "$POOL/nix")" == no ]] \
            || die "$POOL/nix is mounted elsewhere. Unmount it before recovery."
        read -r -p "To confirm Nix-store destruction, type 'DESTROY $POOL/nix': " confirmation \
            || die "Input ended before /nix destruction confirmation."
        [[ "$confirmation" == "DESTROY $POOL/nix" ]] \
            || die "/nix destruction was not confirmed. No EFI or /nix changes have been made."
    else
        echo "Keeping the existing $POOL/nix dataset."
    fi
}

apply_recovery_choices() {
    if (( REFORMAT_EFI )); then
        DESTRUCTIVE_CHANGE_STARTED=1
        log "Reformatting EFI as FAT32 with label NIXBOOT"
        run_root mkfs.fat -F 32 "$BOOTDISK" -n NIXBOOT
        run_root udevadm settle
        [[ "$(readlink -f /dev/disk/by-label/NIXBOOT)" == "$BOOTDISK" ]] \
            || die "The NIXBOOT device link does not resolve to $BOOTDISK after formatting."
    fi

    if (( RECREATE_NIX )); then
        DESTRUCTIVE_CHANGE_STARTED=1
        log "Destroying and recreating $POOL/nix"
        run_root zfs destroy -r "$POOL/nix"
        run_root zfs create -o mountpoint=legacy "$POOL/nix"
    fi
}

mount_recovery_tree() {
    log "Mounting the existing ZeonOS datasets"
    run_root mkdir -p "$TARGET"
    run_root mount -t zfs "$POOL/root" "$TARGET"
    MOUNT_TREE_CREATED=1

    run_root mkdir -p "$TARGET/boot" "$TARGET/nix" "$TARGET/tmp" "$TARGET/persist" "$TARGET/cache"
    run_root mount "$BOOTDISK" "$TARGET/boot"
    run_root mount -t zfs "$POOL/nix" "$TARGET/nix"
    run_root mount -t zfs "$POOL/tmp" "$TARGET/tmp"
    run_root mount -t zfs "$POOL/persist" "$TARGET/persist"
    run_root mount -t zfs "$POOL/cache" "$TARGET/cache"

    printf '\nMounted recovery filesystems:\n'
    findmnt -R "$TARGET"
}

install_desktop() {
    log "Reinstalling NixOS from ${FLAKE_REF}#${HOST}"
    DESTRUCTIVE_CHANGE_STARTED=1
    run_root nixos-install \
        --no-root-passwd \
        --flake "${FLAKE_REF}#${HOST}" \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0

    log "Cleaning stale root channel links (channels are disabled)"
    local channel_path
    for channel_path in \
        "$TARGET/root/.nix-defexpr/channels" \
        "$TARGET/nix/var/nix/profiles/per-user/root/channels"; do
        if [[ -e "$channel_path" || -L "$channel_path" ]]; then
            if run_root rm -rf -- "$channel_path"; then
                printf '  Removed %s\n' "${channel_path#"$TARGET"}"
            else
                warn "Could not remove stale channel path: ${channel_path#"$TARGET"}"
            fi
        fi
    done

    INSTALL_COMPLETED=1
}

main() {
    local revision

    check_dependencies
    cat <<'INTRODUCTION'

ZeonOS desktop recovery installer

This script imports and reinstalls the existing encrypted zroot pool.
It does NOT repartition the disk or destroy the root dataset.

Existing datasets expected:
  - zroot/root     -> /
  - zroot/nix      -> /nix
  - zroot/tmp      -> /tmp
  - zroot/persist  -> /persist
  - zroot/cache    -> /cache

Optional destructive operations (both default to No):
  - Reformat the EFI partition labelled NIXBOOT.
  - Destroy and recreate zroot/nix, including its snapshots.

Your home directory is inside zroot/root. This script does not intentionally
format or destroy zroot/root, zroot/persist, zroot/tmp, or zroot/cache.
INTRODUCTION

    read -r -p "Git revision [${DEFAULT_REVISION}]: " revision \
        || die "Could not read Git revision."
    REVISION="${revision:-$DEFAULT_REVISION}"
    [[ "$REVISION" =~ ^[A-Za-z0-9._/-]+$ ]] \
        || die "Revision contains unsupported characters: $REVISION"

    validate_flake
    set_live_host_id
    import_pool
    validate_pool_datasets
    identify_boot_partition

    # All configuration, pool, dataset, and device checks have passed before
    # either optional destructive operation is offered.
    collect_recovery_choices
    apply_recovery_choices
    mount_recovery_tree
    install_desktop
}

main "$@"
