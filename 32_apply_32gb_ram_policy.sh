#!/usr/bin/env bash
set -euo pipefail

SYSCTL_FILE="/etc/sysctl.d/80-omen-32gb-memory.conf"
ZRAM_FILE="/etc/systemd/zram-generator.conf"

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

ram_kb="$(awk '/MemTotal/ {print $2}' /proc/meminfo)"
ram_gb="$((ram_kb / 1024 / 1024))"

echo "Detected RAM: ${ram_gb} GiB"
if (( ram_gb < 28 )); then
  echo "This policy is intended for the 32GB RAM configuration. Aborting."
  exit 1
fi

echo "Writing ${SYSCTL_FILE}..."
cat > "${SYSCTL_FILE}" <<'EOF'
# HP OMEN Fedora profile for 32GB RAM.
# Keep zram available, but prefer RAM before compressed swap on this machine.
vm.swappiness = 20
vm.vfs_cache_pressure = 75
EOF

echo "Ensuring zram remains sized to installed RAM..."
cat > "${ZRAM_FILE}" <<'EOF'
[zram0]
zram-size = ram
compression-algorithm = zstd
EOF

sysctl --system >/dev/null

echo "32GB RAM policy applied."
echo "Current values:"
printf 'vm.swappiness = '
cat /proc/sys/vm/swappiness
printf 'vm.vfs_cache_pressure = '
cat /proc/sys/vm/vfs_cache_pressure
echo "Current swap:"
swapon --show
