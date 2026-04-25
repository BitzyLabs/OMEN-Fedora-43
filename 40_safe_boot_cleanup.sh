#!/usr/bin/env bash
set -euo pipefail

# One-time cleanup helper for the malformed crypttab entry and stale
# readahead/NumLock config.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_root="/root/bitzy-safe-cleanup-${timestamp}"

root_source="$(findmnt -no SOURCE / 2>/dev/null || true)"
root_name=""
if [[ "${root_source}" == /dev/mapper/* ]]; then
  root_name="$(basename "${root_source}")"
fi

backup_file() {
  local src="$1"
  if [[ -e "${src}" ]]; then
    install -d -m 0700 "${backup_root}$(dirname "${src}")"
    cp -a "${src}" "${backup_root}${src}"
  fi
}

crypttab_has_stale_lines() {
  [[ -f /etc/crypttab ]] || return 1
  awk '
    /^[[:space:]]*#/ || NF==0 { next }
    $2 !~ /^(UUID=|LABEL=|PARTUUID=|PARTLABEL=|\/dev\/|\/dev\/disk\/)/ { bad=1 }
    END { exit !bad }
  ' /etc/crypttab
}

numlock_defaults_present() {
  [[ -f /etc/dconf/db/local.d/00-numlock ]] &&
  grep -q 'remember-numlock-state=true' /etc/dconf/db/local.d/00-numlock &&
  grep -q 'numlock-state=true' /etc/dconf/db/local.d/00-numlock &&
  [[ -f /etc/dconf/db/gdm.d/00-numlock ]] &&
  grep -q 'remember-numlock-state=true' /etc/dconf/db/gdm.d/00-numlock &&
  grep -q 'numlock-state=true' /etc/dconf/db/gdm.d/00-numlock
}

cleanup_needed=false
if crypttab_has_stale_lines; then
  cleanup_needed=true
fi
if [[ -e /etc/udev/rules.d/60-readahead.rules || -e /etc/systemd/system/numlock.service ]]; then
  cleanup_needed=true
fi
if ! numlock_defaults_present; then
  cleanup_needed=true
fi

if ! ${cleanup_needed}; then
  echo "No stale boot, crypttab, or NumLock cleanup work was detected."
  echo "The current state already looks clean."
  exit 0
fi

echo "Creating backups under ${backup_root}"
backup_file /etc/crypttab
backup_file /etc/udev/rules.d/60-readahead.rules
backup_file /etc/systemd/system/numlock.service
backup_file /etc/dconf/db/local.d/00-numlock
backup_file /etc/dconf/db/gdm.d/00-numlock

if [[ -f /etc/crypttab ]]; then
  awk '
    /^[[:space:]]*#/ || NF==0 { print; next }
    $2 ~ /^(UUID=|LABEL=|PARTUUID=|PARTLABEL=|\/dev\/|\/dev\/disk\/)/ { print; next }
  ' /etc/crypttab > /etc/crypttab.cleaned
  mv /etc/crypttab.cleaned /etc/crypttab
fi

if [[ -n "${root_name}" ]]; then
  if [[ ! -f /etc/crypttab ]]; then
    : > /etc/crypttab
  fi

  if ! grep -qE "^${root_name}[[:space:]]" /etc/crypttab; then
    printf '%s UUID=%s none discard\n' "${root_name}" "${root_name#luks-}" >> /etc/crypttab
  else
    sed -i -E "/^${root_name}[[:space:]]/ { /discard/! s/\$/ discard/ }" /etc/crypttab
  fi
fi

install -d -m 0755 /etc/udev/rules.d
rm -f /etc/udev/rules.d/60-readahead.rules

systemctl disable --now numlock.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/numlock.service

install -d -m 0755 /etc/dconf/db/local.d
cat >/etc/dconf/db/local.d/00-numlock <<'EOF'
[org/gnome/desktop/peripherals/keyboard]
remember-numlock-state=true
numlock-state=true
EOF

install -d -m 0755 /etc/dconf/db/gdm.d
cat >/etc/dconf/db/gdm.d/00-numlock <<'EOF'
[org/gnome/desktop/peripherals/keyboard]
remember-numlock-state=true
numlock-state=true
EOF

dconf update
udevadm control --reload
if [[ -n "${root_name}" ]]; then
  /usr/bin/blockdev --setra 8192 "/dev/mapper/${root_name}" || true
fi
systemctl daemon-reload
systemctl reset-failed systemd-cryptsetup@GNU.service >/dev/null 2>&1 || true

echo
echo "Cleanup complete."
echo "Backups: ${backup_root}"
echo "Reboot to pick up the crypttab cleanup and the NumLock dconf defaults."
