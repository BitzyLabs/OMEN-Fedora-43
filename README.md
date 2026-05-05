Machine-specific setup, tuning, upgrade, and recovery scripts for this HP OMEN 15 Fedora Workstation profile.

Current known-good state:
- Fedora 44 Workstation is booting on kernel `6.19.14-300.fc44.x86_64`.
- NVIDIA is loading under Secure Boot with signer `bitzyOMN_1777103913_00e66fd5`.
- Suspend remains set to `mem_sleep_default=s2idle`, with `/sys/power/mem_sleep` showing `[s2idle] deep`.
- The text LUKS prompt path remains active through `plymouth.enable=0`.
- `systemctl --failed --no-pager` reports no failed units after the Fedora 44 upgrade.

Start here:
- `00_fedora43_omen15_guided_setup.sh`: interactive launcher for a fresh install or later maintenance. This is the main entrypoint for this folder.
- The launcher now performs basic state checks for the main tweaks and skips obvious already-applied items instead of blindly re-running them.

Recommended fresh-install path:
1. Run `bash 00_fedora43_omen15_guided_setup.sh`.
2. Use the storage audit and NVMe SSD tuning path first.
3. If you want NumLock already on at the LUKS prompt, enable early-boot NumLock and then switch to the text LUKS prompt. On this machine, that is the reliable path.
4. If you use NVIDIA with Secure Boot, run step 1, reboot and enroll the MOK key, then run step 2.
5. Only use the cleanup script if you are repairing stale local tweaks or boot config damage.

Fresh-install safe scripts:
- `10_storage_audit.sh`: read-only storage audit for NVMe, HDD, LUKS readahead, TRIM, and kernel args.
- `20_nvme_ssd_optimise_and_audit.sh`: NVMe-focused tuning and audit. Detects the current encrypted root mapper instead of hardcoding the old install's UUIDs.
- `30_zram_and_persistent_cpu_performance.sh`: optional "maximum responsiveness" mode. Keeps the CPU in persistent `performance` mode and can increase heat and fan noise.
- `50_balanced_cpu_policy.sh`: optional rollback from the always-`performance` CPU policy.
- `60_enable_early_boot_numlock_dracut.sh`: enables the `dracut` NumLock module for the LUKS prompt and early virtual consoles.
- `70_force_text_luks_prompt_for_numlock.sh`: optional Plymouth workaround. Disables Plymouth fully with `plymouth.enable=0` so the LUKS prompt uses the text console, where the dracut NumLock hook can apply.
- `71_restore_graphical_luks_prompt.sh`: rollback for `70_force_text_luks_prompt_for_numlock.sh`. Restores the graphical LUKS prompt.
- `72_enable_verbose_text_boot.sh`: optional text-boot companion for `70_force_text_luks_prompt_for_numlock.sh`. Removes `rhgb quiet` so kernel and service messages stay visible during boot.
- `73_restore_quiet_boot.sh`: rollback for `72_enable_verbose_text_boot.sh`. Restores the quieter Fedora boot style without touching the text LUKS prompt setting.
- `80_nvidia_secure_boot_suspend_step1.sh`: NVIDIA + Secure Boot setup, step 1. Imports the akmods key into MOK, installs the driver stack, sets `mem_sleep_default=s2idle`, and enables the NVIDIA suspend services.
- `81_nvidia_secure_boot_suspend_step2.sh`: NVIDIA + Secure Boot setup, step 2. Rebuilds signed NVIDIA modules and refreshes the initramfs after MOK enrollment.

Recovery or migration scripts:
- `40_safe_boot_cleanup.sh`: one-time cleanup helper for malformed `crypttab` lines, stale readahead rules, and stale NumLock service config. This is primarily for fixing previous local script damage, not for a clean new install.
- `90_prepare_fedora44_upgrade.sh`: Fedora 43 to Fedora 44 upgrade helper for this machine. Disables the problematic `pgAdmin4`, `nextdns`, and `NetBird` package repos, keeps the active systemd-resolved NextDNS setup intact, refreshes Fedora 43 packages, downloads the Fedora 44 offline upgrade payload, and then asks before rebooting into the upgrade. This was used successfully for the Fedora 44 migration.
- `91_restore_gnome_extensions_after_fedora44.sh`: restores the user GNOME extensions that were temporarily disabled before the Fedora 44 upgrade. It intentionally does not restore `gtk4-ding@smedius.gitlab.com`, because that extension was tied to the previous GNOME startup freeze. This script was run after Fedora 44 booted successfully.

Deprecated scripts:
- `deprecated/90_bootup_numlock_wrong_cpu_service.sh`: originally mislabeled as a NumLock script, but actually created a CPU-governor service.
- `deprecated/95_enable_numlockx_system_service_wayland.sh`: legacy system-service `numlockx` approach. Not suitable for this GNOME Wayland session.

Machine notes:
- Active NextDNS on this machine is configured through `/etc/systemd/resolved.conf.d/nextdns.conf`, not through the `nextdns` RPM repo or daemon. Disabling the `nextdns` package repo for Fedora upgrades does not remove the active DNS-over-TLS setup.
- Fedora 44 upgrade prep left the broken `pgAdmin4`, `nextdns`, and `NetBird` package repos disabled. Re-enable them only after confirming their Fedora 44 metadata and signing keys are healthy.
- The graphical-session `numlockx` user service was removed because it triggered portal and screencast prompts under GNOME Wayland.
- The early-boot NumLock path for this machine should come from `dracut`, not from `numlockx`.
- On this Fedora build, `rd.plymouth=0` was not enough because `plymouth-start.service` still honors `plymouth.enable=0`. The text LUKS workaround therefore uses `plymouth.enable=0`.
- If you keep the text-mode LUKS prompt and also want scrolling boot messages afterward, use `72_enable_verbose_text_boot.sh`. That only removes `rhgb quiet`.
- `20_nvme_ssd_optimise_and_audit.sh` now detects the current root mapper, so it is safer to reuse after a reinstall on the same machine.
- `40_safe_boot_cleanup.sh` now filters malformed `crypttab` lines instead of restoring the previous install's hardcoded UUIDs.
- Legacy filename copies `nvidia-suspend-step1.sh` and `nvidia-suspend-step2.sh` now live in this folder too for compatibility, but the canonical copies are `80_*` and `81_*`.
