#!/usr/bin/env bash
set -euo pipefail

# Optional rollback from the persistent performance policy on this machine.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

already_balanced=false
if ! systemctl is-enabled cpu-performance.service >/dev/null 2>&1; then
  if [[ -n "${SUDO_USER:-}" ]]; then
    user_id="$(id -u "${SUDO_USER}")"
    user_bus="/run/user/${user_id}/bus"
    if [[ -S "${user_bus}" ]]; then
      current_profile="$(runuser -u "${SUDO_USER}" -- env \
        XDG_RUNTIME_DIR="/run/user/${user_id}" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=${user_bus}" \
        powerprofilesctl get 2>/dev/null || true)"
      if [[ "${current_profile}" == "balanced" ]]; then
        already_balanced=true
      fi
    fi
  fi
fi

if ${already_balanced}; then
  echo "Balanced CPU policy already appears active."
  exit 0
fi

systemctl disable --now cpu-performance.service >/dev/null 2>&1 || true
systemctl disable --now numlock.service >/dev/null 2>&1 || true
systemctl daemon-reload

if [[ -n "${SUDO_USER:-}" ]]; then
  user_id="$(id -u "${SUDO_USER}")"
  user_bus="/run/user/${user_id}/bus"
  if [[ -S "${user_bus}" ]]; then
    runuser -u "${SUDO_USER}" -- env \
      XDG_RUNTIME_DIR="/run/user/${user_id}" \
      DBUS_SESSION_BUS_ADDRESS="unix:path=${user_bus}" \
      powerprofilesctl set balanced || true
  fi
fi

echo "Balanced CPU policy applied."
echo "Current power profile:"
powerprofilesctl get 2>/dev/null || echo "powerprofilesctl unavailable in this context"
echo "Current governor:"
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || true
echo "Turbo disabled flag (1 means disabled):"
cat /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null || true
