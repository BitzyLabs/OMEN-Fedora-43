#!/usr/bin/env bash
set -euo pipefail

# Roll back the Plymouth override added by
# 70_force_text_luks_prompt_for_numlock.sh.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="/root/bitzy-plymouth-restore-${timestamp}"
kernel_args=("plymouth.enable=0" "rd.plymouth=0")

backup_file() {
  local src="$1"
  if [[ -e "${src}" ]]; then
    install -d -m 0700 "${backup_root}$(dirname "${src}")"
    cp -a "${src}" "${backup_root}${src}"
  fi
}

has_any_override=false
for kernel_arg in "${kernel_args[@]}"; do
  if grep -Eq "(^|[[:space:]])${kernel_arg}([[:space:]]|$)" /etc/kernel/cmdline 2>/dev/null; then
    has_any_override=true
  fi
done

if ! ${has_any_override}; then
  echo "Graphical LUKS prompt settings already appear restored."
  echo "No changes were needed."
  exit 0
fi

remove_arg() {
  local file="$1"
  local arg="$2"

  [[ -e "${file}" ]] || return 0

  if [[ "${file}" == "/etc/kernel/cmdline" ]]; then
    awk -v arg="${arg}" '{
      out = ""
      for (i = 1; i <= NF; ++i) {
        if ($i != arg) {
          out = out (out ? OFS : "") $i
        }
      }
      print out
    }' "${file}" >"${file}.tmp"
    mv "${file}.tmp" "${file}"
    return 0
  fi

  sed -i -E "s/(^GRUB_CMDLINE_LINUX=\".*)[[:space:]]${arg}([[:space:]]|\")/\1\2/" "${file}"
  sed -i -E 's/[[:space:]]+"/"/' "${file}"
}

echo "Creating backups under ${backup_root}"
backup_file /etc/kernel/cmdline
backup_file /etc/default/grub

echo "Removing Plymouth override arguments persistently..."
for kernel_arg in "${kernel_args[@]}"; do
  remove_arg /etc/kernel/cmdline "${kernel_arg}"
  remove_arg /etc/default/grub "${kernel_arg}"
done

echo "Updating installed kernel entries..."
for kernel_arg in "${kernel_args[@]}"; do
  grubby --update-kernel=ALL --remove-args="${kernel_arg}" >/dev/null || true
done

echo
echo "Current kernel command line defaults:"
[[ -f /etc/kernel/cmdline ]] && echo "/etc/kernel/cmdline: $(cat /etc/kernel/cmdline)"
[[ -f /etc/default/grub ]] && grep '^GRUB_CMDLINE_LINUX=' /etc/default/grub || true

echo
echo "Done."
echo "Backups: ${backup_root}"
echo "Reboot to restore the graphical LUKS prompt behavior."
