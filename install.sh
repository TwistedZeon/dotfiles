#!/usr/bin/env bash
set -Eeuo pipefail

# Personal ZeonOS installer for the desktop configuration.
# WARNING: this repartitions and formats the entire selected disk.

readonly REPO="github:TwistedZeon/dotfiles"
readonly DEFAULT_REVISION="master"
readonly HOST="desktop"
readonly POOL="zroot"
readonly TARGET="/mnt"

DISK=""
BOOTDISK=""
SWAPDISK=""
ZFSDISK=""
ZFS_DEVICE=""
USE_ENCRYPTION="n"
TARGET_HOST_ID=""
ANSWER=""
SWAP_ACTIVE=0
POOL_CREATE_ATTEMPTED=0
MOUNT_CLEANUP_NEEDED=0
DISK_MODIFICATION_STARTED=0
INSTALL_COMPLETED=0
declare -A DISK_MAJMIN_SET=()

log()  { printf '\n==> %s\n' "$*"; }
warn() { printf '\n[WARNING] %s\n' "$*" >&2; }
die()  { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }

run_root() {
    if (( EUID == 0 )); then "$@"; else sudo "$@"; fi
}

ask_yes_no() {
    local prompt="$1" answer
    while true; do
        read -r -p "$prompt [y/n]: " answer || die "Input ended while waiting for an answer."
        case "${answer,,}" in
            y|yes) ANSWER="y"; return 0 ;;
            n|no)  ANSWER="n"; return 0 ;;
            *) echo "Please answer yes or no." ;;
        esac
    done
}

flake_eval_raw() {
    nix eval --raw \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0 "$1"
}

cleanup() {
    local status=$? cleanup_failed=0 unmount_failed=0
    trap - EXIT INT TERM
    set +e

    # nixos-install may leave bind mounts below /mnt; unmount the whole tree.
    if (( MOUNT_CLEANUP_NEEDED )) && mountpoint -q "$TARGET"; then
        if run_root umount --recursive "$TARGET"; then
            echo "Unmounted the installation tree."
        else
            warn "Could not completely unmount $TARGET."
            unmount_failed=1
            cleanup_failed=1
        fi
    fi

    if (( SWAP_ACTIVE )); then
        if run_root swapoff "$SWAPDISK"; then
            echo "Deactivated installer swap."
            SWAP_ACTIVE=0
        else
            warn "Could not deactivate $SWAPDISK."
            cleanup_failed=1
        fi
    fi

    # Export only a pool this run attempted to create. Never destroy it.
    if (( POOL_CREATE_ATTEMPTED )) && run_root zpool list -H -o name 2>/dev/null | grep -Fxq "$POOL"; then
        if (( unmount_failed )); then
            warn "$POOL remains imported because the installation tree could not be unmounted."
            cleanup_failed=1
        elif run_root zpool export "$POOL"; then
            echo "Exported $POOL."
        else
            warn "Could not export $POOL. It remains imported."
            cleanup_failed=1
        fi
    fi

    if (( cleanup_failed )); then
        warn "Automatic cleanup was incomplete. Inspect mounts, swap, and 'zpool status' before retrying."
        (( status != 0 )) || status=1
    fi

    if (( INSTALL_COMPLETED && cleanup_failed )); then
        warn "NixOS installation itself completed, but cleanup did not. Do not reboot until the remaining mounts/pool state have been checked."
    elif (( status != 0 )); then
        if (( DISK_MODIFICATION_STARTED )); then
            warn "Installation stopped after disk preparation began. Cleanup cannot restore erased data, partitions, or datasets."
        else
            warn "Installation stopped before disk preparation. No disk changes were made by this installer."
        fi
    elif (( INSTALL_COMPLETED )); then
        echo
        echo "Installation completed. Installer mounts and swap were cleaned up."
        echo "The ZFS pool was exported; it is now safe to reboot."
    else
        echo "Installer exited without completing an installation."
    fi
    exit "$status"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

check_dependencies() {
    local name
    local -a required=(awk basename blkdiscard blkid blockdev findmnt grep lsblk mkfs.fat modprobe mount mountpoint mkswap nix nixos-install rm sgdisk sed sort swapon swapoff sleep tee umount udevadm wipefs xargs zfs zpool)
    (( EUID == 0 )) || required+=(sudo)
    for name in "${required[@]}"; do
        command -v "$name" >/dev/null 2>&1 || die "Required command not found: $name"
    done
    [[ -r /proc/self/mountinfo ]] || die "/proc/self/mountinfo is unavailable."
    [[ -d /sys/firmware/efi ]] || die "The live installer was not booted in UEFI mode. Reboot the ISO using UEFI before installing Limine."
    (( EUID == 0 )) || sudo -v

    if findmnt -rn -o TARGET | grep -Eq '^/mnt(/|$)'; then
        die "There are already mounts at or below /mnt. Inspect and unmount them before starting."
    fi
}

select_disk() {
    local selection choice disk size model transport bytes i
    local minimum_zfs_bytes=$((64 * 1024 * 1024 * 1024))
    local fixed_partition_bytes=$((17 * 1024 * 1024 * 1024 + 2 * 1024 * 1024))
    local -a disks=()

    log "Available disks"
    lsblk -o NAME,PATH,SIZE,TYPE,MODEL,TRAN,RO,RM,MOUNTPOINTS
    mapfile -t disks < <(lsblk -dnpo NAME,TYPE | awk '$2 == "disk" && $1 !~ /^\/dev\/(zram|ram|loop)/ { print $1 }')
    ((${#disks[@]} > 0)) || die "No whole disks were detected."

    printf '\nSelect the disk to erase and install ZeonOS onto:\n\n'
    for i in "${!disks[@]}"; do
        disk="${disks[i]}"
        size="$(lsblk -dnro SIZE "$disk" | xargs)"
        model="$(lsblk -dnro MODEL "$disk" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
        transport="$(lsblk -dnro TRAN "$disk" | xargs)"
        [[ -n "$model" ]] || model="Model not reported"
        [[ -n "$transport" ]] || transport="Transport not reported"
        printf '  %d) %-20s %-10s %-28s %s\n' "$((i + 1))" "$disk" "$size" "$model" "$transport"
    done

    while true; do
        read -r -p $'\nEnter the disk number (or q to quit): ' selection || die "Input ended while selecting a disk."
        case "${selection,,}" in
            q|quit) echo "Installation cancelled."; exit 0 ;;
        esac
        if [[ "$selection" =~ ^[0-9]+$ ]]; then
            choice=$((10#$selection))
            if (( choice >= 1 && choice <= ${#disks[@]} )); then
                DISK="${disks[choice - 1]}"
                break
            fi
        fi
        echo "Invalid selection. Choose a listed number or q."
    done

    [[ -b "$DISK" ]] || die "Selected device is not a block device: $DISK"
    [[ "$(lsblk -dnro TYPE "$DISK")" == disk ]] || die "Selected device is not a whole disk: $DISK"
    [[ "$(lsblk -dnro RO "$DISK")" == 0 ]] || die "Selected disk is read-only: $DISK"
    bytes="$(blockdev --getsize64 "$DISK")"
    (( bytes >= fixed_partition_bytes + minimum_zfs_bytes )) \
        || die "Selected disk must leave at least 64 GiB for ZFS after the 1 GiB EFI and 16 GiB swap partitions."

    # NVMe, MMC, and similar names end in a digit and use 'p' before the partition number.
    if [[ "$(basename "$DISK")" =~ [0-9]$ ]]; then
        BOOTDISK="${DISK}p3"; SWAPDISK="${DISK}p2"; ZFSDISK="${DISK}p1"
    else
        BOOTDISK="${DISK}3"; SWAPDISK="${DISK}2"; ZFSDISK="${DISK}1"
    fi
}

device_uses_selected_disk() {
    local device="$1" major_minor
    [[ -b "$device" ]] || return 1

    # --inverse follows holders such as dm-crypt back to their backing disk.
    while IFS= read -r major_minor; do
        [[ -n "$major_minor" ]] || continue
        [[ -n "${DISK_MAJMIN_SET[$major_minor]+present}" ]] && return 0
    done < <(lsblk --inverse --noheadings --raw --paths --output MAJ:MIN "$device" 2>/dev/null)
    return 1
}

check_disk_in_use() {
    local major_minor mount_point swap_source swap_major_minor pool vdev
    local mounted=0 zroot_imported=0
    DISK_MAJMIN_SET=()

    while read -r _ major_minor; do
        [[ -n "$major_minor" ]] && DISK_MAJMIN_SET["$major_minor"]=1
    done < <(lsblk -nrpo NAME,MAJ:MIN "$DISK")
    ((${#DISK_MAJMIN_SET[@]} > 0)) || die "Could not inspect the selected disk's device tree."

    echo "Checking mounted filesystems, active swap, and imported ZFS pools..."
    while read -r _ _ major_minor _ mount_point _; do
        if device_uses_selected_disk "/dev/block/$major_minor"; then
            printf '  Mounted filesystem: %s (device %s)\n' "$mount_point" "$major_minor"
            mounted=1
        fi
    done < /proc/self/mountinfo
    (( mounted == 0 )) || die "The selected disk has mounted filesystems. Unmount them first."

    while IFS= read -r swap_source; do
        [[ -n "$swap_source" ]] || continue
        if [[ -b "$swap_source" ]]; then
            if device_uses_selected_disk "$swap_source"; then
                die "The selected disk backs active swap ($swap_source). Turn it off first."
            fi
        elif [[ -e "$swap_source" ]]; then
            swap_major_minor="$(findmnt -nro MAJ:MIN -T "$swap_source" 2>/dev/null || true)"
            if [[ -n "$swap_major_minor" ]] && device_uses_selected_disk "/dev/block/$swap_major_minor"; then
                die "The selected disk backs active swap file ($swap_source). Turn it off first."
            fi
        fi
    done < <(swapon --show --noheadings --raw --output NAME)

    while IFS= read -r pool; do
        [[ -n "$pool" ]] || continue
        [[ "$pool" == "$POOL" ]] && zroot_imported=1
        while IFS= read -r vdev; do
            [[ -b "$vdev" ]] || continue
            if device_uses_selected_disk "$vdev"; then
                die "Imported ZFS pool '$pool' uses selected disk device $vdev. Export it first."
            fi
        done < <(run_root zpool status -P "$pool" | awk '$1 ~ /^\/dev\// { print $1 }')
    done < <(run_root zpool list -H -o name 2>/dev/null)
    (( zroot_imported == 0 )) || die "A pool named $POOL is already imported. Export it before installing."
}

validate_flake() {
    local revision="$1" flake_ref="${REPO}/${1}" actual drv_path swap_device encryption_credentials

    log "Validating the desktop flake before touching the disk"
    echo "Repository: $REPO"
    echo "Revision:   $revision"
    echo "Host:       $HOST"
    drv_path="$(flake_eval_raw "${flake_ref}#nixosConfigurations.${HOST}.config.system.build.toplevel.drvPath")" \
        || die "Could not evaluate the desktop configuration. No disk changes have been made."
    [[ "$drv_path" == /nix/store/*.drv ]] || die "Unexpected system derivation returned: $drv_path"

    actual="$(flake_eval_raw "${flake_ref}#nixosConfigurations.${HOST}.config.boot.zfs.devNodes")"
    [[ "$actual" == /dev/disk/by-partuuid ]] || die "ZFS devNodes is '$actual'; this installer requires /dev/disk/by-partuuid."
    for entry in \
        '"/" zroot/root' \
        '"/nix" zroot/nix' \
        '"/tmp" zroot/tmp' \
        '"/persist" zroot/persist' \
        '"/cache" zroot/cache' \
        '"/boot" /dev/disk/by-label/NIXBOOT'; do
        local mount_path expected
        read -r mount_path expected <<< "$entry"
        actual="$(flake_eval_raw "${flake_ref}#nixosConfigurations.${HOST}.config.fileSystems.${mount_path}.device")"
        [[ "$actual" == "$expected" ]] || die "Filesystem $mount_path uses '$actual'; expected '$expected'."
    done

    swap_device="$(nix eval --raw --apply 'swap: (builtins.head swap).device' \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0 \
        "${flake_ref}#nixosConfigurations.${HOST}.config.swapDevices")"
    [[ "$swap_device" == "/dev/disk/by-label/SWAP" ]] || die "Desktop swap device is '$swap_device'; expected /dev/disk/by-label/SWAP."

    TARGET_HOST_ID="$(flake_eval_raw "${flake_ref}#nixosConfigurations.${HOST}.config.networking.hostId")"
    [[ "$TARGET_HOST_ID" =~ ^[[:xdigit:]]{8}$ && "$TARGET_HOST_ID" != "00000000" ]] \
        || die "Desktop networking.hostId must be a non-zero, 8-digit hexadecimal value; got '$TARGET_HOST_ID'."
    encryption_credentials="$(nix eval --json --option experimental-features 'nix-command flakes' --option tarball-ttl 0 "${flake_ref}#nixosConfigurations.${HOST}.config.boot.zfs.requestEncryptionCredentials")"
    [[ "$USE_ENCRYPTION" != y || "$encryption_credentials" == true ]] || die "ZFS encryption was selected, but boot.zfs.requestEncryptionCredentials is not enabled."

    printf '  System derivation: %s\n  ZFS device path:  %s\n  Host ID:          %s\n  Swap device:      %s\n' \
        "$drv_path" "/dev/disk/by-partuuid" "$TARGET_HOST_ID" "$swap_device"
    echo "  Filesystem layout: matches this installer"
}

prepare_discard() {
    local discard_max discard_output
    discard_max="$(lsblk -dnro DISC-MAX "$DISK" 2>/dev/null | xargs || true)"
    if [[ "$discard_max" == 0B || "$discard_max" == 0 || "$discard_max" == - ]]; then
        warn "$DISK reports no discard support. Signature cleanup will still prepare it."
        ask_yes_no "Continue without blkdiscard?"
        [[ "$ANSWER" == y ]] || die "Installation cancelled because discard is unavailable."
        return 0
    fi

    log "Discarding the selected disk (this can take a while)"
    DISK_MODIFICATION_STARTED=1
    if ! discard_output="$(run_root blkdiscard "$DISK" 2>&1)"; then
        printf '%s\n' "$discard_output" >&2
        if grep -Eiq 'operation not supported|not supported|unsupported' <<< "$discard_output"; then
            warn "This device does not support the requested discard operation."
            ask_yes_no "Continue without blkdiscard?"
            [[ "$ANSWER" == y ]] || die "Installation cancelled because discard is unavailable."
        else
            die "blkdiscard failed unexpectedly. Refusing to continue."
        fi
    else
        [[ -z "$discard_output" ]] || printf '%s\n' "$discard_output"
        echo "Disk discard completed."
    fi
}

create_and_mount_dataset() {
    local dataset="$1"
    run_root zfs create -o mountpoint=legacy "$POOL/$dataset"
    run_root mount --mkdir -t zfs "$POOL/$dataset" "$TARGET/$dataset"
}

set_target_host_id() {
    local spl_hostid_parameter="/sys/module/spl/parameters/spl_hostid"
    local expected_hostid actual_hostid
    expected_hostid=$((16#$TARGET_HOST_ID))

    log "Setting the live environment to the desktop's ZFS host ID"

    # The module may already be loaded because the installer checked for pools.
    # spl_hostid is dynamically writable; otherwise pass it when loading SPL.
    if [[ -e "$spl_hostid_parameter" ]]; then
        printf '0x%s\n' "$TARGET_HOST_ID" | run_root tee "$spl_hostid_parameter" >/dev/null \
            || die "Could not update the loaded SPL host ID parameter."
    else
        run_root modprobe spl "spl_hostid=0x${TARGET_HOST_ID}" \
            || die "Could not load the SPL module with the desktop host ID."
    fi

    [[ -r "$spl_hostid_parameter" ]] || die "The SPL host ID parameter is unavailable after configuration."
    actual_hostid="$(< "$spl_hostid_parameter")"
    if [[ "$actual_hostid" == 0x* || "$actual_hostid" == 0X* ]]; then
        actual_hostid=$((actual_hostid))
    fi
    if [[ ! "$actual_hostid" =~ ^[0-9]+$ ]] || (( actual_hostid != expected_hostid )); then
        die "The active SPL host ID does not match the desktop configuration."
    fi

    echo "Verified SPL host ID: $TARGET_HOST_ID"
}

main() {
    local revision confirmation partuuid flake_ref
    local -a encryption_options=()

    check_dependencies
    cat <<'INTRODUCTION'

ZeonOS desktop installer

This installer repartitions and formats the ENTIRE selected disk:
  - Partition 3: 1 GiB EFI system partition, labelled NIXBOOT
  - Partition 2: 16 GiB swap partition, labelled SWAP
  - Partition 1: remaining space for the zroot ZFS pool

ZFS datasets:
  - zroot/root     mounted at /
  - zroot/nix      mounted at /nix
  - zroot/tmp      mounted at /tmp
  - zroot/persist  mounted at /persist
  - zroot/cache    mounted at /cache

IMPORTANT DATA WARNING
Your home directory is stored inside zroot/root, not /persist. Reinstalling
will destroy the existing partition layout and make all files on this disk
inaccessible through their previous filesystems. Sanoid snapshots on this same
disk are NOT an external backup. Make and verify an external backup first.
blkdiscard is attempted when supported, but this is NOT a certified secure erase.

This installer installs only the desktop configuration from:
  github:TwistedZeon/dotfiles
INTRODUCTION

    select_disk
    check_disk_in_use
    ask_yes_no "Enable native ZFS passphrase encryption?"
    USE_ENCRYPTION="$ANSWER"

    read -r -p "Git revision [${DEFAULT_REVISION}]: " revision || die "Could not read Git revision."
    revision="${revision:-$DEFAULT_REVISION}"
    [[ "$revision" =~ ^[A-Za-z0-9._/-]+$ ]] || die "Revision contains unsupported characters: $revision"
    validate_flake "$revision"
    flake_ref="${REPO}/${revision}"

    printf '\nPlanned installation:\n  Disk:       %s\n  EFI:        %s (1 GiB, NIXBOOT)\n  Swap:       %s (16 GiB, SWAP; unencrypted)\n  ZFS:        %s (remaining space)\n  Encryption: %s\n  Flake:      %s#%s\n\n' \
        "$DISK" "$BOOTDISK" "$SWAPDISK" "$ZFSDISK" \
        "$([[ "$USE_ENCRYPTION" == y ]] && echo enabled || echo disabled)" "$flake_ref" "$HOST"
    warn "ALL existing data on $DISK must be treated as lost, including /home/zeon if this is your current system disk."

    read -r -p "To confirm, type the full device path '$DISK': " confirmation \
        || die "Input ended before disk confirmation."
    [[ "$confirmation" == "$DISK" ]] || die "Disk path did not match. Nothing has been formatted."
    check_disk_in_use

    # Configure the live ZFS host ID before any disk operation. This does not
    # modify the selected disk; it ensures the new pool is created with the
    # same host ID declared by the installed desktop configuration.
    set_target_host_id

    prepare_discard
    DISK_MODIFICATION_STARTED=1
    log "Clearing old signatures and partition table"
    run_root wipefs --all "$DISK"
    run_root sgdisk --clear "$DISK"
    log "Creating the existing ZeonOS partition layout"
    run_root sgdisk -n3:1M:+1G -t3:EF00 "$DISK"
    run_root sgdisk -n2:0:+16G -t2:8200 "$DISK"
    run_root sgdisk -n1:0:0 -t1:BF01 "$DISK"
    run_root blockdev --rereadpt "$DISK"
    run_root udevadm settle

    for ((attempt = 1; attempt <= 30; attempt++)); do
        [[ -b "$BOOTDISK" && -b "$SWAPDISK" && -b "$ZFSDISK" ]] && break
        sleep 1
    done
    [[ -b "$BOOTDISK" ]] || die "EFI partition did not appear: $BOOTDISK"
    [[ -b "$SWAPDISK" ]] || die "Swap partition did not appear: $SWAPDISK"
    [[ -b "$ZFSDISK" ]] || die "ZFS partition did not appear: $ZFSDISK"
    for partition in "$BOOTDISK" "$SWAPDISK" "$ZFSDISK"; do
        run_root wipefs --all "$partition"
    done

    log "Formatting EFI and swap"
    run_root mkfs.fat -F 32 "$BOOTDISK" -n NIXBOOT
    run_root mkswap "$SWAPDISK" --label SWAP
    run_root swapon "$SWAPDISK"
    SWAP_ACTIVE=1

    partuuid="$(blkid -s PARTUUID -o value "$ZFSDISK")"
    [[ -n "$partuuid" ]] || die "Could not determine the ZFS partition PARTUUID."
    ZFS_DEVICE="/dev/disk/by-partuuid/${partuuid}"
    run_root udevadm settle
    [[ -b "$ZFS_DEVICE" ]] || die "PARTUUID device link did not appear: $ZFS_DEVICE"

    if [[ "$USE_ENCRYPTION" == y ]]; then
        encryption_options=(-O encryption=aes-256-gcm -O keyformat=passphrase -O keylocation=prompt)
    fi
    log "Creating the ZFS pool"
    POOL_CREATE_ATTEMPTED=1
    run_root zpool create \
        -o ashift=12 -o autotrim=on \
        -O compression=zstd -O acltype=posixacl -O atime=off \
        -O xattr=sa -O normalization=formD -O mountpoint=none \
        "${encryption_options[@]}" "$POOL" "$ZFS_DEVICE"

    log "Creating and mounting ZFS datasets"
    run_root zfs create -o mountpoint=legacy "$POOL/root"
    run_root zfs snapshot "$POOL/root@blank"
    run_root mkdir -p "$TARGET"
    MOUNT_CLEANUP_NEEDED=1
    run_root mount -t zfs "$POOL/root" "$TARGET"
    run_root mount --mkdir "$BOOTDISK" "$TARGET/boot"
    create_and_mount_dataset nix
    create_and_mount_dataset tmp
    create_and_mount_dataset cache
    create_and_mount_dataset persist

    log "Installing NixOS from ${flake_ref}#${HOST}"
    run_root nixos-install \
        --no-root-passwd \
        --flake "${flake_ref}#${HOST}" \
        --option experimental-features 'nix-command flakes' \
        --option tarball-ttl 0

    # nix.channel.enable = false leaves stale root channel links/profiles in
    # some installer scenarios. NixOS's own installer test removes these exact
    # paths after the first flake activation to avoid the Nix issue #9574
    # fallback warning on subsequent rebuilds. Do this while the target's
    # root and /nix filesystems are still mounted. This is best-effort only.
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

main "$@"
