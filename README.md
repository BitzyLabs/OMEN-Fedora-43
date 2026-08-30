Machine-specific setup, tuning, upgrade, and recovery scripts for this HP OMEN 15 Fedora Workstation profile.

Current known-good state:
- Fedora 44 Workstation is booting on the Fedora 44 kernel series.
- NVIDIA must use RPM Fusion's 580xx legacy branch on this GTX 1050 Ti Mobile; NVIDIA 595 intentionally ignores this GPU.
- `83_fix_nouveau_binding_fedora44.sh` switches the system from the unsupported 595 branch to `xorg-x11-drv-nvidia-580xx`/`akmod-nvidia-580xx`, keeps nouveau out of initramfs, and persists the proprietary akmods override.
- Suspend remains set to `mem_sleep_default=s2idle`, with `/sys/power/mem_sleep` showing `[s2idle] deep`.
- The text LUKS prompt path remains active through `plymouth.enable=0`.
- Verbose text boot is currently enabled.
- NVMe SSD tuning is detected as applied: root is mounted with `discard=async`, the stale readahead udev rule is absent, and the NVMe scheduler/queue settings are `mq-deadline` and `128`.
- `systemctl --failed --no-pager` reports no failed units.
- The active desktop power profile is currently `power-saver`.
- RAM has been upgraded to 32GB. Current zram is sized to installed RAM, and `32_apply_32gb_ram_policy.sh` can lower swappiness while retaining zram as a safety net.
- The current 65W third-party Targus charger is not accepted as online while Fedora is running (`ADP1 online: 0`, `BAT0 status: Discharging`), although the laptop can charge while powered off. Treat this as a charger wattage/compatibility or runtime ACPI/EC issue until tested with a proper HP OMEN-rated charger.

Start here:
- `00_fedora43_omen15_guided_setup.sh`: interactive launcher for a fresh install or later maintenance. This is the main entrypoint for this folder.
- The launcher performs basic state checks for the main tweaks and skips obvious already-applied items instead of blindly re-running them. It also reports current power profile, AC adapter state, and battery state.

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
- `32_apply_32gb_ram_policy.sh`: optional 32GB RAM policy. Keeps zram sized to RAM, sets `vm.swappiness=20`, and sets `vm.vfs_cache_pressure=75` so the system prefers physical RAM and retains useful filesystem cache longer.
- `50_balanced_cpu_policy.sh`: optional rollback from the always-`performance` CPU policy.
- `60_enable_early_boot_numlock_dracut.sh`: enables the `dracut` NumLock module for the LUKS prompt and early virtual consoles.
- `70_force_text_luks_prompt_for_numlock.sh`: optional Plymouth workaround. Disables Plymouth fully with `plymouth.enable=0` so the LUKS prompt uses the text console, where the dracut NumLock hook can apply.
- `71_restore_graphical_luks_prompt.sh`: rollback for `70_force_text_luks_prompt_for_numlock.sh`. Restores the graphical LUKS prompt.
- `72_enable_verbose_text_boot.sh`: optional text-boot companion for `70_force_text_luks_prompt_for_numlock.sh`. Removes `rhgb quiet` so kernel and service messages stay visible during boot.
- `73_restore_quiet_boot.sh`: rollback for `72_enable_verbose_text_boot.sh`. Restores the quieter Fedora boot style without touching the text LUKS prompt setting.
- `80_nvidia_secure_boot_suspend_step1.sh`: NVIDIA + Secure Boot setup, step 1. Imports the akmods key into MOK, installs the 580xx legacy driver stack, sets `mem_sleep_default=s2idle`, and enables the NVIDIA suspend services.
- `81_nvidia_secure_boot_suspend_step2.sh`: NVIDIA + Secure Boot setup, step 2. Rebuilds signed NVIDIA 580xx modules and refreshes the initramfs after MOK enrollment.
- `83_fix_nouveau_binding_fedora44.sh`: repair helper for Fedora 44/kernel updates where `nouveau` binds the NVIDIA GPU or the unsupported NVIDIA 595 branch is installed. Switches to RPM Fusion 580xx legacy packages, writes persistent blacklist/dracut config, forces the proprietary akmod path via `/etc/rpm/macros.omen-nvidia-closed`, rebuilds the current NVIDIA kmod, and refreshes the initramfs.
- `84_enable_default_nvidia_offload.sh`: user-session preference that makes newly launched GLX/Vulkan apps prefer NVIDIA render offload by default. The internal display panel still remains driven by Intel/i915 on this muxless Optimus laptop.
- `85_restore_default_intel_rendering.sh`: removes the default NVIDIA offload environment preference and returns newly launched apps to Intel/system-default rendering.

Recovery or migration scripts:
- `40_safe_boot_cleanup.sh`: one-time cleanup helper for malformed `crypttab` lines, stale readahead rules, and stale NumLock service config. This is primarily for fixing previous local script damage, not for a clean new install.
- `90_prepare_fedora44_upgrade.sh`: Fedora 43 to Fedora 44 upgrade helper for this machine. Disables the problematic `pgAdmin4`, `nextdns`, and `NetBird` package repos, keeps the active systemd-resolved NextDNS setup intact, refreshes Fedora 43 packages, downloads the Fedora 44 offline upgrade payload, and then asks before rebooting into the upgrade. This was used successfully for the Fedora 44 migration.
- `91_restore_gnome_extensions_after_fedora44.sh`: restores the current installed and active Fedora 44 GNOME extension set for this machine. It intentionally does not restore `gtk4-ding@smedius.gitlab.com`, `ding@rastersoft.com`, `dash-to-panel`, `save-my-windows`, or `disconnect-wifi`.
- `92_charging_diagnostics.sh`: read-only charging diagnostic helper. Reports AC adapter state, battery state, installed kernels, and recent AC/battery kernel log lines. Use this when the laptop charges while powered off but not while Fedora is running.

Deprecated scripts:
- `deprecated/90_bootup_numlock_wrong_cpu_service.sh`: originally mislabeled as a NumLock script, but actually created a CPU-governor service.
- `deprecated/95_enable_numlockx_system_service_wayland.sh`: legacy system-service `numlockx` approach. Not suitable for this GNOME Wayland session.

Machine notes:
- Active NextDNS on this machine is configured through `/etc/systemd/resolved.conf.d/nextdns.conf`, not through the `nextdns` RPM repo or daemon. Disabling the `nextdns` package repo for Fedora upgrades does not remove the active DNS-over-TLS setup.
- Current NextDNS DoT endpoint is `Lachie--FedoraWS-3a4964.dns.nextdns.io` with personalized IPv6 addresses `2a07:a8c0::3a:4964` and `2a07:a8c1::3a:4964`.
- Fedora 44 upgrade prep left the broken `pgAdmin4`, `nextdns`, and `NetBird` package repos disabled. Re-enable them only after confirming their Fedora 44 metadata and signing keys are healthy.
- The extension restore script is matched to the current installed and active GNOME extension set: `add-to-desktop`, `ShutdownTimer`, `clipboard-indicator`, `dash-to-dock`, `drive-menu`, `burn-my-windows`, `CoverflowAltTab`, `todoit`, `monitor`, Fedora's `background-logo`, and `places-menu`. It intentionally leaves DING disabled because `ding@rastersoft.com` caused high CPU after boot.
- `cpu-performance.service` may be enabled as a persistent governor service from earlier tuning, but the current GNOME power profile can still be `power-saver`. Check both before assuming performance mode is active.
- The graphical-session `numlockx` user service was removed because it triggered portal and screencast prompts under GNOME Wayland.
- The early-boot NumLock path for this machine should come from `dracut`, not from `numlockx`.
- On this Fedora build, `rd.plymouth=0` was not enough because `plymouth-start.service` still honors `plymouth.enable=0`. The text LUKS workaround therefore uses `plymouth.enable=0`.
- If you keep the text-mode LUKS prompt and also want scrolling boot messages afterward, use `72_enable_verbose_text_boot.sh`. That only removes `rhgb quiet`.
- `20_nvme_ssd_optimise_and_audit.sh` now detects the current root mapper, so it is safer to reuse after a reinstall on the same machine.
- Fedora 44/Btrfs can report `/` as `/dev/mapper/<luks-id>[/root]`. The launcher and NVMe tuning script strip the Btrfs subvolume suffix before deriving the mapper name, otherwise SSD tuning can be falsely reported as missing.
- If `lspci` shows the NVIDIA GPU is not bound to `nvidia`, or kernel logs say the GTX 1050 Ti is supported only through NVIDIA 580xx Legacy drivers, run `83_fix_nouveau_binding_fedora44.sh` and reboot before diagnosing GNOME display adapter selection.
- Default NVIDIA app rendering is implemented through `~/.config/environment.d/90-nvidia-default-offload.conf`. This changes app rendering preference, not the physical display wiring: Intel still scans out the internal laptop panel.
- `40_safe_boot_cleanup.sh` now filters malformed `crypttab` lines instead of restoring the previous install's hardcoded UUIDs.
- Legacy filename copies `nvidia-suspend-step1.sh` and `nvidia-suspend-step2.sh` now live in this folder too for compatibility, but the canonical copies are `80_*` and `81_*`.
