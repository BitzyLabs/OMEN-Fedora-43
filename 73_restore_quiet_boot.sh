#!/usr/bin/env bash
set -euo pipefail

# Restore Fedora's quieter boot style by re-adding "rhgb quiet".

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="/root/bitzy-quiet-boot-${timestamp}"
kernel_args=("rhgb" "quiet")

backup_file() {
  local src="$1"
  if [[ -e "${src}" ]]; then
    install -d -m 0700 "${backup_root}$(dirname "${src}")"
    cp -a "${src}" "${backup_root}${src}"
  fi
}

has_arg() {
  local file="$1"
  local arg="$2"
  [[ -e "${file}" ]] || return 1
  grep -Eq "(^|[[:space:]])${arg}([[:space:]]|$)" "${file}"
}

if has_arg /etc/kernel/cmdline "rhgb" && has_arg /etc/kernel/cmdline "quiet"; then
  echo "Quiet Fedora boot already appears enabled."
  echo "No changes were needed."
  exit 0
fi

append_arg_once() {
  local file="$1"
  local arg="$2"

  [[ -e "${file}" ]] || return 0

  if grep -Eq "(^|[[:space:]])${arg}([[:space:]]|$)" "${file}"; then
    return 0
  fi

  if [[ "${file}" == "/etc/kernel/cmdline" ]]; then
    printf '%s %s\n' "$(cat "${file}")" "${arg}" | awk '{$1=$1; print}' >"${file}.tmp"
    mv "${file}.tmp" "${file}"
    return 0
  fi

  sed -i -E "/^GRUB_CMDLINE_LINUX=/ {
    /(^|[[:space:]])${arg}([[:space:]]|$)/! s/\"$/ ${arg}\"/
  }" "${file}"
}

echo "Creating backups under ${backup_root}"
backup_file /etc/kernel/cmdline
backup_file /etc/default/grub

echo "Restoring quiet graphical boot arguments..."
for kernel_arg in "${kernel_args[@]}"; do
  append_arg_once /etc/kernel/cmdline "${kernel_arg}"
  append_arg_once /etc/default/grub "${kernel_arg}"
done

echo "Updating installed kernel entries..."
for kernel_arg in "${kernel_args[@]}"; do
  grubby --update-kernel=ALL --args="${kernel_arg}" >/dev/null || true
done

echo
echo "Current kernel command line defaults:"
[[ -f /etc/kernel/cmdline ]] && echo "/etc/kernel/cmdline: $(cat /etc/kernel/cmdline)"
[[ -f /etc/default/grub ]] && grep '^GRUB_CMDLINE_LINUX=' /etc/default/grub || true

echo
echo "Done."
echo "Backups: ${backup_root}"
echo "Reboot to restore the quieter Fedora boot style."
