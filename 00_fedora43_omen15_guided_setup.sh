#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

prompt_yes_no() {
  local prompt="$1"
  while true; do
    read -rp "${prompt} [y/n]: " yn
    case "${yn}" in
      [Yy]*) return 0 ;;
      [Nn]*) return 1 ;;
      *) echo "Please answer y or n." ;;
    esac
  done
}

run_user_script() {
  local script="$1"
  echo
  echo "== Running $(basename "${script}") =="
  bash "${script}"
}

run_root_script() {
  local script="$1"
  echo
  echo "== Running $(basename "${script}") =="
  sudo bash "${script}"
}

has_cmdline_arg() {
  local arg="$1"
  grep -Eq "(^|[[:space:]])${arg}([[:space:]]|$)" /etc/kernel/cmdline 2>/dev/null ||
  grep -Eq "(^|[[:space:]])${arg}([[:space:]]|$)" /proc/cmdline 2>/dev/null
}

root_mapper() {
  local root_source
  root_source="$(findmnt -no SOURCE / 2>/dev/null || true)"
  root_source="${root_source%%\[*}"
  if [[ "${root_source}" == /dev/mapper/* ]]; then
    basename "${root_source}"
  fi
}

nvme_device() {
  lsblk -dno NAME,TYPE | awk '$2=="disk" && $1 ~ /^nvme/ { print $1; exit }'
}

root_discard_active() {
  findmnt -no OPTIONS / 2>/dev/null | grep -qw "discard=async"
}

nvme_tuning_applied() {
  local mapper nvme
  mapper="$(root_mapper)"
  nvme="$(nvme_device)"
  [[ -n "${mapper}" && -n "${nvme}" ]] || return 1
  root_discard_active &&
  [[ ! -e /etc/udev/rules.d/60-readahead.rules ]] &&
  [[ -f /etc/udev/rules.d/60-nvme-scheduler.rules ]] &&
  grep -q "KERNEL==\"${nvme}\"" /etc/udev/rules.d/60-nvme-scheduler.rules 2>/dev/null &&
  grep -q '\[mq-deadline\]' "/sys/block/${nvme}/queue/scheduler" 2>/dev/null &&
  [[ "$(cat "/sys/block/${nvme}/queue/nr_requests" 2>/dev/null)" == "128" ]]
}

numlock_dracut_applied() {
  [[ -f /etc/dracut.conf.d/90-numlock.conf ]] &&
  grep -q 'force_add_dracutmodules+=" numlock "' /etc/dracut.conf.d/90-numlock.conf
}

text_luks_applied() {
  has_cmdline_arg "plymouth.enable=0"
}

verbose_boot_applied() {
  ! has_cmdline_arg "rhgb" && ! has_cmdline_arg "quiet"
}

nvidia_setup_applied() {
  modinfo -F signer nvidia 2>/dev/null | grep -q . &&
  has_cmdline_arg "mem_sleep_default=s2idle"
}

nvidia_closed_akmod_forced() {
  [[ -f /etc/rpm/macros.omen-nvidia-closed ]] &&
  grep -q '^%_without_kmod_nvidia_detect[[:space:]]\+1' /etc/rpm/macros.omen-nvidia-closed
}

nvidia_580xx_installed() {
  rpm -q xorg-x11-drv-nvidia-580xx akmod-nvidia-580xx >/dev/null 2>&1
}

nvidia_driver_bound() {
  lspci -nnk 2>/dev/null |
    awk '
      /NVIDIA Corporation GP107M|NVIDIA Corporation.*GTX 1050 Ti/ { in_gpu=1; next }
      in_gpu && /Kernel driver in use: nvidia/ { found=1 }
      in_gpu && /^[0-9a-fA-F:.]+ / { in_gpu=0 }
      END { exit found ? 0 : 1 }
    '
}

default_nvidia_offload_enabled() {
  config_file="${HOME}/.config/environment.d/90-nvidia-default-offload.conf"
  [[ -f "${config_file}" ]] &&
  grep -q "^__NV_PRIME_RENDER_OFFLOAD=1" "${config_file}"
}

power_profile() {
  powerprofilesctl get 2>/dev/null || echo "unknown"
}

ac_adapter_state() {
  local online
  online="$(cat /sys/class/power_supply/ADP1/online 2>/dev/null || echo "unknown")"
  case "${online}" in
    1) echo "online" ;;
    0) echo "offline/not accepted by OS" ;;
    *) echo "${online}" ;;
  esac
}

battery_summary() {
  local status capacity
  status="$(cat /sys/class/power_supply/BAT0/status 2>/dev/null || echo "unknown")"
  capacity="$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo "unknown")"
  echo "${status}, ${capacity}%"
}

print_status() {
  echo "Current detected state:"
  echo "- Power profile: $(power_profile)"
  echo "- AC adapter: $(ac_adapter_state)"
  echo "- Battery: $(battery_summary)"
  if nvme_tuning_applied; then
    echo "- NVMe SSD tuning: already applied"
  else
    echo "- NVMe SSD tuning: not fully applied"
  fi
  if numlock_dracut_applied; then
    echo "- Early-boot dracut NumLock: already enabled"
  else
    echo "- Early-boot dracut NumLock: not enabled"
  fi
  if text_luks_applied; then
    echo "- Text LUKS prompt: enabled"
  else
    echo "- Text LUKS prompt: not enabled"
  fi
  if verbose_boot_applied; then
    echo "- Verbose text boot: enabled"
  else
    echo "- Verbose text boot: not enabled"
  fi
  if nvidia_setup_applied; then
    echo "- NVIDIA Secure Boot + suspend setup: already configured"
  else
    echo "- NVIDIA Secure Boot + suspend setup: not fully detected"
  fi
  if nvidia_580xx_installed; then
    echo "- NVIDIA 580xx legacy driver stack: installed"
  else
    echo "- NVIDIA 580xx legacy driver stack: not installed"
  fi
  if nvidia_closed_akmod_forced; then
    echo "- NVIDIA Pascal proprietary akmod override: already configured"
  else
    echo "- NVIDIA Pascal proprietary akmod override: not configured"
  fi
  if nvidia_driver_bound; then
    echo "- NVIDIA GPU driver binding: nvidia"
  else
    echo "- NVIDIA GPU driver binding: not nvidia"
  fi
  if default_nvidia_offload_enabled; then
    echo "- Default app rendering preference: NVIDIA offload"
  else
    echo "- Default app rendering preference: Intel/system default"
  fi
  echo
}

run_nvme_tuning() {
  if nvme_tuning_applied; then
    echo "NVMe SSD tuning already appears applied. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/20_nvme_ssd_optimise_and_audit.sh"
}

run_numlock_dracut() {
  if numlock_dracut_applied; then
    echo "Early-boot dracut NumLock support already appears enabled. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/60_enable_early_boot_numlock_dracut.sh"
}

run_text_luks() {
  if text_luks_applied; then
    echo "Text-mode LUKS prompt already appears enabled. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/70_force_text_luks_prompt_for_numlock.sh"
}

run_restore_graphical_luks() {
  if ! text_luks_applied && ! has_cmdline_arg "rd.plymouth=0"; then
    echo "Graphical LUKS prompt already appears restored. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/71_restore_graphical_luks_prompt.sh"
}

run_verbose_boot() {
  if verbose_boot_applied; then
    echo "Verbose text boot already appears enabled. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/72_enable_verbose_text_boot.sh"
}

run_restore_quiet_boot() {
  if has_cmdline_arg "rhgb" && has_cmdline_arg "quiet"; then
    echo "Quiet Fedora boot already appears enabled. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/73_restore_quiet_boot.sh"
}

run_nvidia_step1() {
  if nvidia_setup_applied; then
    echo "NVIDIA Secure Boot + suspend setup already appears configured. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/80_nvidia_secure_boot_suspend_step1.sh"
}

run_nvidia_step2() {
  if modinfo -F signer nvidia 2>/dev/null | grep -q .; then
    echo "Signed NVIDIA module already appears present. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/81_nvidia_secure_boot_suspend_step2.sh"
}

run_nouveau_binding_fix() {
  if nvidia_580xx_installed && nvidia_closed_akmod_forced && nvidia_driver_bound; then
    echo "NVIDIA 580xx legacy stack is installed, the proprietary akmod override is present, and the GPU is bound to nvidia. Skipping."
    return 0
  fi
  run_root_script "${script_dir}/83_fix_nouveau_binding_fedora44.sh"
}

run_charging_diagnostics() {
  run_user_script "${script_dir}/92_charging_diagnostics.sh"
}

run_restore_gnome_extensions() {
  run_user_script "${script_dir}/91_restore_gnome_extensions_after_fedora44.sh"
}

run_enable_default_nvidia_offload() {
  run_user_script "${script_dir}/84_enable_default_nvidia_offload.sh"
}

run_restore_default_intel_rendering() {
  run_user_script "${script_dir}/85_restore_default_intel_rendering.sh"
}

run_32gb_ram_policy() {
  run_root_script "${script_dir}/32_apply_32gb_ram_policy.sh"
}

print_context() {
  local vendor product fedora
  vendor="$(cat /sys/devices/virtual/dmi/id/sys_vendor 2>/dev/null || echo "unknown")"
  product="$(cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null || echo "unknown")"
  fedora="$(rpm -E %fedora 2>/dev/null || echo "unknown")"

  echo "Fedora ${fedora} guided setup and maintenance for this HP OMEN 15 script set."
  echo "Detected vendor: ${vendor}"
  echo "Detected product: ${product}"
  echo
  echo "This wrapper is intended for the same OMEN 15 hardware profile:"
  echo "- encrypted Fedora install on NVMe"
  echo "- optional encrypted HDD"
  echo "- GNOME on Wayland"
  echo "- optional NVIDIA + Secure Boot path"
  echo
  print_status
}

recommended_flow() {
  echo
  echo "Recommended fresh-install walkthrough"
  echo
  echo "This path is tuned for a fresh Fedora install on the same OMEN 15 model."
  echo "Recovery-only cleanup steps stay optional."

  if prompt_yes_no "Run the read-only storage audit first?"; then
    run_user_script "${script_dir}/10_storage_audit.sh"
  fi

  if prompt_yes_no "Apply the NVMe SSD tuning script?"; then
    run_nvme_tuning
  fi

  echo
  echo "NumLock notes:"
  echo "- GNOME can remember NumLock once the session is running."
  echo "- Early-boot NumLock at the LUKS prompt is only reliable on this machine with a text LUKS prompt."

  if prompt_yes_no "Enable early-boot NumLock support in the initramfs?"; then
    run_numlock_dracut

    if prompt_yes_no "Switch the LUKS prompt to text mode so NumLock works there too?"; then
      run_text_luks

      if prompt_yes_no "Also show verbose scrolling boot messages after the text LUKS prompt?"; then
        run_verbose_boot
      fi
    fi
  fi

  echo
  echo "CPU policy notes:"
  echo "- Performance mode makes this laptop feel snappier."
  echo "- It also increases heat and fan noise."

  if prompt_yes_no "Enable the persistent performance CPU/ZRAM profile?"; then
    run_user_script "${script_dir}/30_zram_and_persistent_cpu_performance.sh"
  fi

  echo
  echo "Cleanup notes:"
  echo "- The cleanup script is mainly for repairing stale local tweaks from older scripts."
  echo "- On a clean new install, you usually do not need it."

  if prompt_yes_no "Run the cleanup/recovery script anyway?"; then
    run_root_script "${script_dir}/40_safe_boot_cleanup.sh"
  fi

  echo
  echo "NVIDIA notes:"
  echo "- Step 1 installs the driver, imports the akmods key into MOK, and then requires a reboot."
  echo "- Step 2 is only for after that reboot and blue MOK enrollment."

  if prompt_yes_no "Start the NVIDIA + Secure Boot setup now?"; then
    run_nvidia_step1
    echo
    echo "Stop here."
    echo "Reboot, enroll the MOK key, then rerun this launcher and choose NVIDIA step 2."
    return 0
  fi

  echo
  echo "Recommended walkthrough complete."
}

show_menu() {
  cat <<'EOF'

Choose an action:
  1) Recommended fresh-install walkthrough
  2) Storage audit
  3) Apply NVMe SSD tuning
  4) Cleanup stale boot/crypttab/numlock config
  5) Enable persistent CPU/ZRAM performance profile
  6) Apply 32GB RAM memory policy
  7) Revert to balanced CPU policy
  8) Enable early-boot NumLock via dracut
  9) Force text LUKS prompt for NumLock
 10) Restore graphical LUKS prompt
 11) Enable verbose text boot
 12) Restore quiet boot
 13) NVIDIA Secure Boot + suspend step 1
 14) NVIDIA Secure Boot + suspend step 2
 15) Fix NVIDIA GTX 1050 Ti legacy driver
 16) Charging diagnostics
 17) Restore known-working GNOME extension set
 18) Enable default NVIDIA app rendering
 19) Restore default Intel/system app rendering
 20) Exit
EOF
}

main() {
  print_context

  while true; do
    show_menu
    read -rp "Enter choice [1-20]: " choice
    case "${choice}" in
      1) recommended_flow ;;
      2) run_user_script "${script_dir}/10_storage_audit.sh" ;;
      3) run_nvme_tuning ;;
      4) run_root_script "${script_dir}/40_safe_boot_cleanup.sh" ;;
      5) run_user_script "${script_dir}/30_zram_and_persistent_cpu_performance.sh" ;;
      6) run_32gb_ram_policy ;;
      7) run_root_script "${script_dir}/50_balanced_cpu_policy.sh" ;;
      8) run_numlock_dracut ;;
      9) run_text_luks ;;
      10) run_restore_graphical_luks ;;
      11) run_verbose_boot ;;
      12) run_restore_quiet_boot ;;
      13) run_nvidia_step1 ;;
      14) run_nvidia_step2 ;;
      15) run_nouveau_binding_fix ;;
      16) run_charging_diagnostics ;;
      17) run_restore_gnome_extensions ;;
      18) run_enable_default_nvidia_offload ;;
      19) run_restore_default_intel_rendering ;;
      20) exit 0 ;;
      *) echo "Invalid choice." ;;
    esac
  done
}

main "$@"
