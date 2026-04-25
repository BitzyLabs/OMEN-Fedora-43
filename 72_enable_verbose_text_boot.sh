#!/usr/bin/env bash
set -euo pipefail

# With plymouth disabled, Fedora still keeps boot quiet if "rhgb quiet" are
# present. Remove them to keep kernel and service messages visible during boot.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="/root/bitzy-verbose-text-boot-${timestamp}"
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

if ! has_arg /etc/kernel/cmdline "rhgb" && ! has_arg /etc/kernel/cmdline "quiet"; then
  echo "Verbose text boot already appears enabled."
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

echo "Removing quiet graphical boot arguments..."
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
echo "Reboot to see verbose text boot messages."
