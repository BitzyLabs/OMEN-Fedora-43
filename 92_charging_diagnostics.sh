#!/usr/bin/env bash
set -euo pipefail

echo "OMEN charging diagnostics"
echo

echo "System:"
echo "- Fedora: $(rpm -E %fedora 2>/dev/null || echo unknown)"
echo "- Kernel: $(uname -r)"
echo "- Power profile: $(powerprofilesctl get 2>/dev/null || echo unknown)"
echo

read_supply() {
  local path="$1"
  local file="$2"
  cat "/sys/class/power_supply/${path}/${file}" 2>/dev/null || echo "unknown"
}

ac_online="$(read_supply ADP1 online)"
battery_status="$(read_supply BAT0 status)"
battery_capacity="$(read_supply BAT0 capacity)"

echo "Power supply:"
echo "- ADP1 online: ${ac_online}"
echo "- BAT0 status: ${battery_status}"
echo "- BAT0 capacity: ${battery_capacity}%"
echo

if [[ "${ac_online}" == "0" && "${battery_status}" == "Discharging" ]]; then
  echo "Interpretation:"
  echo "- The OS does not currently accept the AC adapter as online."
  echo "- If the laptop charges while powered off, suspect runtime ACPI/EC handling or an undersized/non-HP charger."
  echo "- A 65W third-party charger can be insufficient for an HP OMEN while the machine is running."
  echo
  echo "Recommended checks:"
  echo "1. Test with the original HP OMEN charger or a charger matching the laptop's required input rating."
  echo "2. Boot an older installed kernel from GRUB and recheck ADP1/BAT0."
  echo "3. Keep power-saver enabled while diagnosing."
fi

echo
echo "Installed kernels:"
rpm -qa | grep '^kernel-core' | sort || true

echo
echo "Recent AC/battery kernel log lines:"
journalctl -b 0 -k --no-pager 2>/dev/null |
  grep -Ei 'ACPI: AC|ADP1|battery|adapter|charger|power_supply|hp_wmi|wmi' |
  tail -n 80 || true
