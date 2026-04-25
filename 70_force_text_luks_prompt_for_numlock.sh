#!/usr/bin/env bash
set -euo pipefail

# On this Fedora 43 OMEN setup, dracut's 90numlock hook is present in the
# initramfs, but the graphical LUKS prompt is still handled by Plymouth. Fully
# disabling Plymouth forces a text LUKS prompt, where the dracut NumLock hook
# can apply.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="/root/bitzy-plymouth-text-luks-${timestamp}"
kernel_arg="plymouth.enable=0"
legacy_arg="rd.plymouth=0"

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

if has_arg /etc/kernel/cmdline "${kernel_arg}" || has_arg /proc/cmdline "${kernel_arg}"; then
  echo "Text-mode LUKS prompt is already enabled with ${kernel_arg}."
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
    /${arg}/! s/\"$/ ${arg}\"/
  }" "${file}"
}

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

echo "Ensuring dracut NumLock support remains enabled..."
install -d -m 0755 /etc/dracut.conf.d
cat >/etc/dracut.conf.d/90-numlock.conf <<'EOF'
force_add_dracutmodules+=" numlock "
EOF

echo "Removing the earlier initramfs-only Plymouth override if present..."
remove_arg /etc/kernel/cmdline "${legacy_arg}"
remove_arg /etc/default/grub "${legacy_arg}"
grubby --update-kernel=ALL --remove-args="${legacy_arg}" >/dev/null || true

echo "Adding ${kernel_arg} persistently..."
append_arg_once /etc/kernel/cmdline "${kernel_arg}"
append_arg_once /etc/default/grub "${kernel_arg}"

echo "Updating installed kernel entries..."
grubby --update-kernel=ALL --args="${kernel_arg}" >/dev/null

echo
echo "Current kernel command line defaults:"
[[ -f /etc/kernel/cmdline ]] && echo "/etc/kernel/cmdline: $(cat /etc/kernel/cmdline)"
[[ -f /etc/default/grub ]] && grep '^GRUB_CMDLINE_LINUX=' /etc/default/grub || true

echo
echo "Done."
echo "Backups: ${backup_root}"
echo "Reboot to test the text-mode LUKS prompt with NumLock enabled."
echo "This disables the Plymouth splash entirely, including the graphical LUKS prompt."
