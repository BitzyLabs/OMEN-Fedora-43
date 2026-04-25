#!/usr/bin/env bash
set -euo pipefail

# Enable early-boot NumLock via dracut's built-in 90numlock module.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="/root/bitzy-numlock-${timestamp}"

backup_file() {
  local src="$1"
  if [[ -e "${src}" ]]; then
    install -d -m 0700 "${backup_root}$(dirname "${src}")"
    cp -a "${src}" "${backup_root}${src}"
  fi
}

numlock_configured() {
  [[ -f /etc/dracut.conf.d/90-numlock.conf ]] &&
  grep -q 'force_add_dracutmodules+=" numlock "' /etc/dracut.conf.d/90-numlock.conf
}

numlock_present_in_initramfs() {
  lsinitrd "/boot/initramfs-$(uname -r).img" | grep -E '90numlock|numlock\.sh|setleds' >/dev/null
}

if numlock_configured && numlock_present_in_initramfs && ! systemctl is-enabled numlock.service >/dev/null 2>&1; then
  echo "Early-boot dracut NumLock support already appears enabled."
  echo "No changes were needed."
  exit 0
fi

echo "Creating backups under ${backup_root}"
backup_file /etc/systemd/system/numlock.service
backup_file /etc/dracut.conf.d/90-numlock.conf

echo "Disabling the broken system numlock.service..."
systemctl disable --now numlock.service >/dev/null 2>&1 || true

install -d -m 0755 /etc/dracut.conf.d
cat >/etc/dracut.conf.d/90-numlock.conf <<'EOF'
force_add_dracutmodules+=" numlock "
EOF

echo "Rebuilding initramfs with the dracut numlock module..."
dracut --regenerate-all --force

echo
echo "Verifying initramfs contents..."
if lsinitrd "/boot/initramfs-$(uname -r).img" | grep -E '90numlock|numlock\.sh|setleds' >/dev/null; then
  echo "Early-boot numlock support is present in the current initramfs."
else
  echo "Early-boot numlock support was not detected in the current initramfs."
  exit 1
fi

echo
echo "Done."
echo "Backups: ${backup_root}"
echo "Reboot to test NumLock at the LUKS prompt."
echo "If the LUKS prompt is still graphical and NumLock remains off there,"
echo "run: sudo bash ${script_dir}/70_force_text_luks_prompt_for_numlock.sh"
