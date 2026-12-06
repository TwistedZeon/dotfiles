# ZeonOS — My NixOS Configuration

This is my personal NixOS flake and the configuration I use for my main desktop. This README is my operating manual: it records how the repository is organized, how to reinstall or recover the desktop, how to get GitHub working after a fresh install, and which storage details are important to remember.

The repository is primarily for my own use. The instructions below assume I am working with my own machine and `TwistedZeon/dotfiles`, not setting up a fork for someone else.

> [!CAUTION]
> **A fresh installation erases the entire selected disk.** My home directory (`/home/zeon`) is stored inside `zroot/root`, not `/persist`. The fresh installer destroys the existing partition table and ZFS pool on the selected disk. Before using it on my actual desktop, I must make and verify an external backup of everything I need to keep.

---

## Quick reference

Run normal maintenance commands from `~/nixos`.

| Task | Command |
|---|---|
| Preview which store paths would be built or downloaded | `nixos-rebuild dry-build --flake .#desktop` |
| Build the configuration without activating it | `sudo nixos-rebuild build --flake .#desktop` |
| Build and preview activation changes without applying them | `sudo nixos-rebuild dry-activate --flake .#desktop` |
| Test a configuration temporarily until reboot or another activation | `sudo nixos-rebuild test --flake .#desktop` |
| Rebuild and activate the desktop configuration | `sudo nixos-rebuild switch --flake .#desktop` |
| Build and make the configuration the next boot default | `sudo nixos-rebuild boot --flake .#desktop` |
| Roll back to the previous system generation | `sudo nixos-rebuild switch --rollback` |
| Update all flake inputs | `nix flake update` |
| Show the current Git branch and working-tree status | `git status -sb` |
| Review uncommitted changes | `git diff` |

`dry-build` checks which store paths would need to be built or downloaded, but does not build or activate the new system. `dry-activate` builds the configuration and reports the activation changes it expects to make, such as services that may need restarting, without applying those changes. Its report is not guaranteed to be complete.

These commands serve different purposes: use `dry-build` for an initial preview, `build` to verify that the configuration builds successfully, and `dry-activate` to inspect anticipated activation changes. For changes that could affect the running desktop, use `test` or validate the configuration in a VM before committing to a permanent switch.

The primary flake configuration is `desktop`. A separate `vm` configuration is also available for virtual machines. However, **`install.sh` and `recover.sh` are specifically designed for the desktop's ZFS storage layout**. They must not be used to install or recover the ext4-based `vm` configuration.

---

## My system

The `desktop` configuration is built around this machine:

| Component | Current setup |
|---|---|
| Host configuration | `desktop` |
| CPU | AMD Ryzen 5 5600 |
| GPU | AMD Radeon RX 6700 XT, 12 GB |
| Memory | 32 GB |
| Main SSD | XPG GAMMIX S70 BLADE, approximately 2 TB |
| Filesystem | OpenZFS, pool `zroot` |
| Kernel | Linux 7.2.15 from the pinned `nixpkgs-kernel` input |
| OpenZFS | 2.4.4 (`zfs_unstable` in the desktop configuration) |
| Desktop | Umbriel with Noctalia shell and greeter |
| File manager | Luciole |
| Shell | Fish |

The kernel comes from the pinned `nixpkgs-kernel` input. OpenZFS is selected separately through `pkgs.zfs_unstable` in the shared ZFS module. The tested combination is Linux 7.2.15 with OpenZFS 2.4.4. When updating either input or package version, verify kernel-module compatibility and rebuild the desktop configuration.

The flake uses Nixpkgs unstable, `flake-parts`, `import-tree`, and Home Manager. `flake.lock` records the exact input revisions used by the repository.

---

## Repository layout

The host configurations live under `modules/hosts/`, not in a top-level `hosts/` directory.

```text
.
├── modules/
│   ├── features/                 # Shared NixOS features
│   │   ├── umbriel/              # Umbriel compositor configuration
│   │   └── zfs.nix               # Shared desktop ZFS layout and Sanoid settings
│   ├── home-manager/
│   │   ├── home-manager.nix
│   │   └── features/             # Fish, GTK, apps, Noctalia, Luciole, etc.
│   ├── hosts/
│   │   ├── desktop/
│   │   │   ├── config.nix        # Main desktop configuration
│   │   │   ├── default.nix       # desktop flake output
│   │   │   ├── drives.nix        # Additional Btrfs drive mounts
│   │   │   └── hardware.nix      # Desktop hardware and kernel settings
│   │   └── vm/
│   │       ├── config.nix        # Separate VM configuration
│   │       ├── default.nix       # vm flake output
│   │       └── hardware.nix      # VM hardware and ext4 UUID filesystems
│   └── parts.nix
├── pkgs/                         # Local package derivations
├── flake.nix                     # Flake inputs and import-tree entry point
├── flake.lock                    # Locked input revisions
├── install.sh                    # Fresh desktop installation (destructive)
├── recover.sh                    # Recovery of an existing desktop ZFS pool
└── README.md
```

Useful places to look:

- `flake.nix` — input definitions and the `import-tree` entry point.
- `flake.lock` — pinned versions/revisions of all inputs.
- `modules/hosts/desktop/` — desktop-specific hardware, storage, and system settings.
- `modules/hosts/vm/` — the separate VM configuration. Its root and boot filesystems are ext4/UUID-based; it does not import the shared ZFS module.
- `modules/features/zfs.nix` — ZFS pool settings, filesystem declarations, host ID, and Sanoid policy.
- `modules/hosts/desktop/drives.nix` — the three additional Btrfs drive mounts.
- `modules/home-manager/features/` — user applications and desktop preferences.
- `pkgs/` — packages maintained in this repository.

Because `import-tree` discovers modules from the module tree, follow the existing naming and module conventions when adding or moving files.

---

## Storage layout and important data notes

### Partition layout created by `install.sh`

The partition numbering is intentionally unusual. Keep it consistent with `modules/features/zfs.nix` and `recover.sh`.

| Partition | Size | Purpose | Label / identity |
|---|---:|---|---|
| Partition 1 | Remaining disk space | ZFS vdev for pool `zroot` | ZFS device is referenced by PARTUUID |
| Partition 2 | 16 GiB | Physical swap | `SWAP` |
| Partition 3 | 1 GiB | EFI System Partition, FAT32 | `NIXBOOT` |

The installer handles device naming for disks such as `/dev/sda` and `/dev/nvme0n1`. It requires UEFI boot and uses `/dev/disk/by-partuuid` for ZFS device discovery.

### ZFS pool and datasets

The pool is `zroot`. The installer creates it with these properties:

- `ashift=12`
- `autotrim=on`
- `compression=zstd`
- `acltype=posixacl`
- `atime=off`
- `xattr=sa`
- `normalization=formD`
- pool/root mountpoint set to `none`

Native ZFS encryption is optional during a fresh install. When enabled, the pool is created with AES-256-GCM passphrase encryption and `keylocation=prompt`. The desktop configuration evaluates with `boot.zfs.requestEncryptionCredentials = true`, which allows NixOS to request the passphrase during boot.

The five datasets use legacy mounts, managed by the NixOS filesystem declarations:

| Dataset | Mount point | Notes |
|---|---|---|
| `zroot/root` | `/` | Contains the operating system **and `/home/zeon`** |
| `zroot/nix` | `/nix` | Nix store and installed system closures |
| `zroot/tmp` | `/tmp` | Temporary files |
| `zroot/persist` | `/persist` | Currently exists but is effectively empty |
| `zroot/cache` | `/cache` | Cache storage |

The installer creates an initial snapshot named `zroot/root@blank`. That snapshot is only a snapshot; this repository does not currently configure automatic root rollback or a complete Impermanence setup. Do not assume that `/` is automatically reset at boot. The installer also does not run `nixos-generate-config` or generate hardware modules: it installs the desktop hardware configuration already defined in this flake. It is intended for this desktop layout, not as a generic installer for new hardware.

### `/persist`, snapshots, and backups

The shared ZFS module configures Sanoid snapshots for `zroot/persist` with this retention policy:

| Snapshot type | Retention |
|---|---:|
| Hourly | 50 |
| Daily | 15 |
| Weekly | 3 |
| Monthly | 1 |

At the time this README was written, `/persist` was empty (96 KiB reported usage, with no files or directories inside it). I have not configured Impermanence mappings that move my home directory or application settings into `/persist`.

**My actual home directory is on `zroot/root`.** The `/persist` snapshots therefore do not protect my home directory, and snapshots stored in the same pool are not an external backup. A disk failure or fresh install can destroy the live data and its local snapshots together.

The old persist snapshot export/restore prompts were removed from `install.sh` because they did not back up the data I actually need to protect. The installer creates a fresh empty `zroot/persist` dataset. It does not back up or restore `/home/zeon`.

Before a fresh installation, I need a separate, verified backup of my actual files (especially `/home/zeon`) on storage that is not the disk being erased. I have not yet documented a complete `zroot/root` backup-and-restore procedure here; do not treat this README or the `/persist` snapshots as one.

### Swap and encryption

The installer creates a 16 GiB physical swap partition labelled `SWAP`. It is currently **unencrypted**. The desktop configuration also enables ZRAM. ZFS encryption does not encrypt the separate physical swap partition, so this is a known limitation of the current setup. Encrypted swap can be considered as a separate configuration change; it is not part of the current installer.

---

## Fresh desktop installation

Use `install.sh` only when I intend to erase a disk and create a completely fresh desktop installation. This is not an in-place reinstall and does not preserve the existing ZFS pool or home directory.

### Before starting

1. Make and verify an external backup of everything I want to keep. Pay particular attention to `/home/zeon`, because it lives on `zroot/root`.
2. Make sure the backup is on a different physical device or remote storage—not another partition on the target disk.
3. Have the ZFS passphrase ready if I choose encryption.
4. Confirm that the target disk is the one I intend to erase. Identify it by model and capacity, not only by `/dev/sdX` or `/dev/nvmeX` name.
5. Ensure the desktop flake configuration has been committed and pushed to GitHub if I intend to install the latest remote `master` revision.
6. Have a working internet connection in the NixOS live environment.

> The script checks the selected disk, but no software check can replace careful identification of the physical target. The final confirmation requires typing the full device path.

### 1. Boot the NixOS live ISO

Boot a current x86_64 NixOS minimal/live ISO in **UEFI mode**. The installer refuses to run if `/sys/firmware/efi` is missing. Connect to the network and open a terminal.

Check disks before starting:

```sh
lsblk -o NAME,PATH,SIZE,TYPE,MODEL,TRAN,RO,RM,MOUNTPOINTS
```

### 2. Download, inspect, and run the installer

The installer is a Bash script. Do not run it with `sh`.

```sh
curl -fL https://raw.githubusercontent.com/TwistedZeon/dotfiles/master/install.sh -o /tmp/install.sh
less /tmp/install.sh
bash /tmp/install.sh
```

The URL downloads the copy currently published on GitHub's `master` branch. A local commit is not enough: changes must be pushed before the live ISO can download them from GitHub.

### 3. Understand the installer prompts

| Prompt / stage | What it means |
|---|---|
| Disk selection | The script lists whole disks and requires a manual selection. It does not automatically choose `/dev/vda`. `q` cancels. |
| Disk safety checks | It checks whether the selected disk backs mounted filesystems, active swap, or imported ZFS pools. It also checks size and read-only status. |
| ZFS encryption | Choose `y` to use native passphrase encryption, or `n` for an unencrypted pool. The passphrase is entered during pool creation. |
| Git revision | Press Enter for `master`, or enter another branch/tag/commit. |
| Flake validation | Before the disk is changed, the installer evaluates the selected desktop flake and checks the expected ZFS device path, filesystems, swap label, host ID, and encryption option. |
| Final disk confirmation | Review the displayed disk and partition plan. Type the exact full device path (for example `/dev/nvme0n1`) to authorize the destructive operation. Anything else cancels. |
| Discard | If the disk supports discard, the installer attempts `blkdiscard`. If unsupported, it asks whether to continue without it. An unexpected discard failure stops the script. |

### 4. What the installer does

After the final disk confirmation, the installer:

1. Sets the live environment's SPL host ID to the value from the desktop flake (`f3c50b52`) and verifies it.
2. Attempts discard when supported. This is storage preparation, **not a certified secure erase**.
3. Clears old filesystem signatures and the old partition table.
4. Creates the three partitions in the layout shown above.
5. Waits for the partition device nodes to appear and clears stale signatures from them.
6. Formats the EFI partition as FAT32 labelled `NIXBOOT` and initializes the physical swap partition labelled `SWAP`.
7. Resolves the ZFS partition's PARTUUID and creates `zroot` using `/dev/disk/by-partuuid/...`.
8. Creates `root`, `nix`, `tmp`, `cache`, and `persist`, all with `mountpoint=legacy`.
9. Creates `zroot/root@blank` and mounts the installation tree under `/mnt`.
10. Runs `nixos-install` for `github:TwistedZeon/dotfiles/<revision>#desktop`.
11. Removes two stale root channel paths from the new installation because channels are disabled in this configuration.
12. Unmounts the installation tree, deactivates the installer's swap, and exports the newly created pool.

The pool properties and dataset names are listed in the Storage section above. The script deliberately does not restore a persist snapshot.

### 5. Channel warnings during installation

`nixos-install` may still print warnings that these paths exist even though channels are disabled:

```text
/root/.nix-defexpr/channels
/nix/var/nix/profiles/per-user/root/channels
```

Both scripts remove these stale paths from the target installation after `nixos-install` completes. The warning can therefore appear in the installation output even though cleanup runs successfully afterward. If the script reports that it removed the paths, that is expected.

### 6. Finish the installation

When the script reports that installation completed, that the installation tree was unmounted, swap was deactivated, and `zroot` was exported:

1. Reboot.
2. Remove the live ISO/USB so the machine boots from its installed disk.
3. Enter the ZFS passphrase at boot if encryption was enabled.
4. Log in using the initial user credentials defined by the desktop configuration.
5. Verify ZFS, mounts, kernel, and swap (see Verification below).
6. Restore my backed-up personal files and SSH key only after checking the backup and target paths carefully.

If the script reports incomplete cleanup, do not reboot blindly. Inspect remaining mounts, swap state, and `zpool status` first.

---

## First boot: Git and GitHub setup

The public repository can be fetched by Nix without my GitHub SSH key. GitHub SSH setup is needed for my normal workflow—cloning the repository for editing and pushing commits—not for the installer to download the public flake.

Also, enabling GitHub SSH authentication does **not** require enabling the OpenSSH server (`services.openssh`) on my NixOS machine. The SSH client connects outward to GitHub; the SSH server setting controls inbound connections to my machine. I currently leave the NixOS SSH server disabled.

### 1. Set my Git commit identity

Use the name and email I want shown in commit metadata. A GitHub noreply address is an option if I do not want my personal email shown in commits.

```sh
git config --global user.name "My Name"
git config --global user.email "MY_GITHUB_EMAIL_OR_NOREPLY_ADDRESS"
```

Check the values:

```sh
git config --global --list
```

### 2. Check for an existing SSH key before creating one

```sh
ls -la ~/.ssh
```

If I already have a key I intend to use, do not overwrite it. Otherwise, create an Ed25519 key:

```sh
mkdir -p ~/.ssh
chmod 700 ~/.ssh
ssh-keygen -t ed25519 -C "MY_GITHUB_EMAIL_OR_NOREPLY_ADDRESS"
```

Accept the default path (`~/.ssh/id_ed25519`) unless I deliberately choose another. Use a passphrase for the private key.

If an SSH agent is not already running in my Fish session, start one and add the key:

```fish
eval (ssh-agent -c)
ssh-add ~/.ssh/id_ed25519
```

If the desktop/session already manages an agent, I only need to add the key; I should not start unnecessary extra agents.

### 3. Add the public key to GitHub

Display the public key:

```sh
cat ~/.ssh/id_ed25519.pub
```

In GitHub, open **Settings → SSH and GPG keys → New SSH key**, give it a recognizable title, and paste the public key.

Only upload the `.pub` file contents. **Never upload, commit, or share `~/.ssh/id_ed25519` without the `.pub` extension.** That is the private key.

GitHub's instructions: [Connecting to GitHub with SSH](https://docs.github.com/en/authentication/connecting-to-github-with-ssh).

### 4. Test SSH authentication

```sh
ssh -T git@github.com
```

On first connection, verify GitHub's presented SSH host-key fingerprint against GitHub's published fingerprints before accepting it. A successful response saying GitHub does not provide shell access is normal; it means authentication worked.

### 5. Clone my repository

If `~/nixos` does not already exist:

```sh
git clone git@github.com:TwistedZeon/dotfiles.git ~/nixos
cd ~/nixos
```

Check that `origin` points to my repository:

```sh
git remote -v
```

### 6. Important backup reminder for SSH keys

A fresh installation erases the disk containing `/home/zeon`, including `~/.ssh`, unless I restore those files from an external backup. `/persist` does not currently hold my home directory or SSH keys. Back up the private key securely if I want to reuse it after reinstalling; never put it in this repository.

---

## Everyday maintenance

### Rebuild the desktop

```sh
cd ~/nixos
sudo nixos-rebuild switch --flake .#desktop
```

Other useful modes:

```sh
# Build only; do not activate
sudo nixos-rebuild build --flake .#desktop

# Activate temporarily for testing; not selected as the next boot generation
sudo nixos-rebuild test --flake .#desktop

# Build and make the result the default for the next boot
sudo nixos-rebuild boot --flake .#desktop
```

The `vm` flake output is separate:

```sh
sudo nixos-rebuild switch --flake .#vm
```

The `vm` output is not the target of `install.sh` or `recover.sh`. Check `modules/hosts/vm/` before changing its UUID-based ext4 storage configuration.

### Update flake inputs

I do not need to update upstream inputs every time I change my own Nix files. When I deliberately want to update them:

```sh
cd ~/nixos
nix flake update
git diff -- flake.lock
```

Build before switching:

```sh
sudo nixos-rebuild build --flake .#desktop
```

If the build succeeds and the change is intentional:

```sh
sudo nixos-rebuild switch --flake .#desktop
```

Pay particular attention to the pinned `nixpkgs-kernel` input and OpenZFS compatibility when updating. Review and commit `flake.lock` changes deliberately.

### Commit and push changes

Review before staging:

```sh
git status -sb
git diff
```

Stage only the files I intend to commit, then commit and push:

```sh
git add modules/... flake.lock
git commit -m "Describe the configuration change"
git push
```

Use the actual paths that changed instead of copying the placeholder `modules/...` literally. Check `git status` before committing so I do not accidentally add local backups, build outputs, or secrets.

Remember: **a local commit is not available to the live ISO's `curl` command until I push it to GitHub.** The install and recovery commands below fetch scripts from the remote `master` branch.

---

## System recovery

Use `recover.sh` when the existing desktop installation needs NixOS reinstalled but the existing `zroot` pool and its datasets are still present and healthy. It does not repartition the disk or create a replacement pool.

The recovery script expects the ZeonOS single-disk layout:

- The ZFS vdev is partition 1 on one whole disk.
- The EFI partition is partition 3 on that same disk.
- The EFI filesystem is FAT32 labelled `NIXBOOT`.
- The pool is named `zroot` and uses `/dev/disk/by-partuuid` device discovery.
- The datasets `root`, `nix`, `tmp`, `persist`, and `cache` all exist.
- The pool must report `ONLINE` before the script proceeds.

If the pool is missing, cannot be imported, has a degraded/offline health state, uses a different layout, or is on a multi-vdev/mirrored arrangement, stop and investigate. This script is not a general ZFS pool repair tool.

### 1. Try a less destructive recovery first

If the machine still boots, consider selecting an earlier NixOS generation from Limine before reinstalling. If the current system boots but a recent rebuild caused the problem, a rollback may be sufficient:

```sh
sudo nixos-rebuild switch --rollback
```

### 2. Boot the NixOS live ISO

Boot the live ISO in **UEFI mode**, connect to the network, and open a terminal. Make sure `/mnt` is not already being used by another mount or recovery attempt.

Inspect disks and labels:

```sh
lsblk -o NAME,PATH,SIZE,TYPE,MODEL,FSTYPE,LABEL,MOUNTPOINTS
```

### 3. Download, inspect, and run the recovery script

```sh
curl -fL https://raw.githubusercontent.com/TwistedZeon/dotfiles/master/recover.sh -o /tmp/recover.sh
less /tmp/recover.sh
bash /tmp/recover.sh
```

Run it with Bash, not `sh`. As with the fresh installer, the live ISO downloads the copy published on GitHub `master`; push the intended script revision first.

### 4. What recovery validates

Before it offers either destructive option, the script:

1. Checks UEFI mode, required tools, and that there are no existing mounts under `/mnt`.
2. Evaluates the selected desktop flake and verifies its expected filesystem layout, swap label, ZFS device path, encryption boot option, and host ID.
3. Sets the live environment's SPL host ID to the desktop value (`f3c50b52`).
4. Attempts a normal import of `zroot` without mounting datasets automatically.
5. If the import error specifically indicates that the pool may be active elsewhere, it offers a forced import only after an explicit `FORCE IMPORT zroot` confirmation.
6. Verifies that all five expected datasets exist and are not mounted elsewhere.
7. If the pool is encrypted, loads its existing encryption key and verifies that the key is available. Then checks that the pool health is `ONLINE`.
8. Finds the ZFS vdev's parent disk and identifies partition 3 on that same disk as the EFI partition.

**Do not force an import just to get past an error.** A forced import can corrupt data if another machine is genuinely accessing the pool. Only consider it after confirming the pool is not active anywhere else and understanding the warning.

### 5. Understand the two optional destructive choices

Both options default to **No**. Leave them at No for ordinary recovery unless I have a specific reason to use them.

| Prompt | Effect | Confirmation |
|---|---|---|
| Reformat `NIXBOOT` EFI? | Recreates the FAT32 filesystem on partition 3 and removes the existing EFI/bootloader files. It does not intentionally destroy ZFS datasets. | Type `FORMAT NIXBOOT` after choosing Yes. |
| Destroy and recreate `zroot/nix`? | Removes the Nix store and snapshots belonging to `zroot/nix`, then creates a new empty dataset. Packages and system closures must be downloaded or built again. The script refuses if child datasets exist. | Type `DESTROY zroot/nix` after choosing Yes. |

The script does not intentionally format or destroy `zroot/root`, `zroot/persist`, `zroot/tmp`, or `zroot/cache`. `/home/zeon` is inside `zroot/root` and is preserved by the recovery procedure. The script does, however, reinstall the operating system into the mounted root filesystem; this is not a substitute for a backup.

### 6. What recovery does after the choices

The script mounts each existing filesystem exactly once under `/mnt`:

- `zroot/root` at `/mnt`
- EFI at `/mnt/boot`
- `zroot/nix` at `/mnt/nix`
- `zroot/tmp` at `/mnt/tmp`
- `zroot/persist` at `/mnt/persist`
- `zroot/cache` at `/mnt/cache`

It then runs `nixos-install` for the desktop flake and removes the stale root channel paths from the installed system. On success, it unmounts the recovery tree and exports `zroot` if this run imported it.

If cleanup is incomplete, do not reboot blindly. Follow the script's warning and inspect mounts and `zpool status` first. Cleanup releases resources; it cannot undo an EFI format or a deliberate `/nix` recreation.

---

## Verification after installation or recovery

After the system boots and I unlock ZFS, these commands check the important pieces:

```sh
# Kernel version
uname -r

# Pool health
sudo zpool status -x

# Encryption settings and key state
sudo zfs get encryption,keystatus zroot

# Expected filesystem mounts
findmnt -T /
findmnt -T /nix
findmnt -T /tmp
findmnt -T /persist
findmnt -T /cache
findmnt -T /boot

# Physical swap
swapon --show

# Failed systemd units
systemctl --failed --no-pager
```

Expected desktop details include Linux `7.2.15`, OpenZFS `2.4.4`, a healthy `zroot` pool, and the five datasets mounted at their expected locations. If native ZFS encryption was selected, `keystatus` should be `available` after boot unlocks the pool.

---

## Proxmox VM testing notes

I successfully tested both scripts in a disposable Proxmox VM using the `desktop` configuration. These settings worked for the test VM:

| Setting | Test value |
|---|---|
| Firmware | OVMF (UEFI) |
| Machine | q35 |
| CPU | 4 cores, type `host` |
| Memory | 8 GiB |
| Test disk | 160 GiB SATA disk |
| Network | E1000 |
| Display | **VirtIO-GPU** |

The display adapter mattered. The Proxmox default display caused EGL/software-rendering errors when starting the Noctalia greeter and Umbriel. VirGL failed to start because the Proxmox host could not initialize EGL/render-node access. **VirtIO-GPU worked** and allowed the desktop session to start.

The VM does not have my three physical Btrfs drives, so their UUID-based mounts report missing-device timeouts during boot. The mount definitions already use `nofail`. The login loop was ultimately caused by the virtual graphics path, not by those drive mounts.

The installed desktop configuration does not enable the OpenSSH server. For a VM test, use its local terminal/console unless I deliberately change that configuration. GitHub SSH authentication is separate and does not require enabling inbound SSH on the machine.

Secure Boot is not currently configured by either installer. The scripts require UEFI mode and install the existing Limine setup, but they do not enroll Secure Boot keys or set up a signing-key backup. Treat Secure Boot as a separate future configuration task.

---

## Troubleshooting reminders

### The installer refuses to select or format a disk

- Confirm the live ISO is booted in UEFI mode.
- Check that the intended whole disk is visible with `lsblk`.
- Make sure none of its partitions are mounted or used for active swap.
- Make sure no imported ZFS pool uses the selected disk.
- Check that `/mnt` is not already mounted from a previous attempt.
- Verify the device path carefully before entering the final confirmation.

### The ZFS pool cannot be imported during recovery

- Check that the correct disk is visible and the PARTUUID links exist.
- Confirm the live environment host ID was set by the script.
- Check whether the pool is already imported elsewhere.
- Do not use forced import unless the specific active-pool warning appears and I have verified that no other system is using the pool.
- If the pool health is not `ONLINE`, stop and diagnose it before reinstalling NixOS.

### Noctalia greeter appears, but Umbriel returns to the greeter in Proxmox

Check the VM's virtual Display setting. For the tested Proxmox setup, use **VirtIO-GPU**. Default graphics produced EGL/software-rendering errors; VirGL did not initialize on the host.

### Missing physical drive warnings in the VM

The desktop configuration expects the drives declared in `modules/hosts/desktop/drives.nix`. A VM without those devices can log missing-UUID or device-timeout messages. Check:

```sh
systemctl --failed --no-pager
journalctl -b -p err --no-pager
```

Do not remove or rewrite the real desktop drive UUIDs just to make the test VM look cleaner. First distinguish missing test hardware from an actual desktop boot problem.

### Inspect ZFS and mounts

```sh
sudo zpool status -x
sudo zfs list -r -o name,used,refer,mountpoint zroot
sudo zfs list -t snapshot -r zroot
findmnt -T /
findmnt -T /home/zeon
```

Remember that `/home/zeon` is part of `zroot/root`.

---

## Personal reminders

- `install.sh` is destructive and is only for a fresh desktop installation.
- `recover.sh` is for an existing, importable, healthy single-disk `zroot` installation.
- Always run these scripts with `bash`, never `sh`.
- Push local commits before expecting the live ISO's GitHub download commands to retrieve them.
- Back up `/home/zeon` and other important files externally before a fresh install. `/persist` is currently empty and does not contain my home directory.
- Same-pool ZFS snapshots are not an external backup.
- The `zroot/root@blank` snapshot does not by itself make the root filesystem ephemeral or automatically roll it back.
- Physical swap is currently unencrypted, even when the ZFS pool is encrypted.
- Keep the pinned kernel and OpenZFS versions compatible when updating `nixpkgs-kernel`.
- Keep private SSH keys, passwords, password hashes, API tokens, and other secrets out of Git.
- The Proxmox display setting that worked for Umbriel/Noctalia was VirtIO-GPU.
