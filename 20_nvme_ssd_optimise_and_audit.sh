#!/bin/bash
# Safe NVMe-focused optimization + audit for this Fedora 43 HP OMEN 15 setup.
# Leaves HDD mappings alone and detects the current encrypted root mapper.

set -euo pipefail

detect_root_mapper() {
    local root_source
    root_source="$(findmnt -no SOURCE / 2>/dev/null || true)"
    root_source="${root_source%%\[*}"
    if [[ "$root_source" == /dev/mapper/* ]]; then
        basename "$root_source"
    fi
}

NVME_DEVICE="$(lsblk -dno NAME,TYPE | awk '$2=="disk" && $1 ~ /^nvme/ { print $1; exit }')"
HDD_DEVICE="$(lsblk -dno NAME,TYPE | awk '$2=="disk" && $1 ~ /^sd/ { print $1; exit }')"
ROOT_MAPPER="$(detect_root_mapper || true)"

if [[ -z "$NVME_DEVICE" ]]; then
    echo "No NVMe disk detected. Aborting."
    exit 1
fi

if [[ -z "$ROOT_MAPPER" ]]; then
    echo "Could not detect an encrypted root mapper under /dev/mapper. Aborting."
    exit 1
fi

if [[ ! -f /etc/crypttab ]]; then
    echo "/etc/crypttab is missing. Aborting."
    exit 1
fi

root_discard_present() {
    grep -qE "^${ROOT_MAPPER}[[:space:]].*discard" /etc/crypttab
}

nvme_rule_present() {
    [[ -f /etc/udev/rules.d/60-nvme-scheduler.rules ]] &&
    grep -q "KERNEL==\"${NVME_DEVICE}\"" /etc/udev/rules.d/60-nvme-scheduler.rules &&
    grep -q 'ATTR{queue/scheduler}="mq-deadline"' /etc/udev/rules.d/60-nvme-scheduler.rules &&
    grep -q 'ATTR{queue/nr_requests}="128"' /etc/udev/rules.d/60-nvme-scheduler.rules
}

runtime_tuned() {
    grep -q '\[mq-deadline\]' "/sys/block/${NVME_DEVICE}/queue/scheduler" &&
    [[ "$(cat "/sys/block/${NVME_DEVICE}/queue/nr_requests")" == "128" ]] &&
    [[ "$(blockdev --getra "/dev/mapper/${ROOT_MAPPER}")" == "8192" ]]
}

already_applied=false
if root_discard_present && nvme_rule_present && runtime_tuned && [[ ! -e /etc/udev/rules.d/60-readahead.rules ]]; then
    already_applied=true
fi

if ${already_applied}; then
    echo "NVMe SSD tuning already appears applied for the current root mapper."
    echo "Skipping changes and showing the audit report."
else

# -----------------------------
# 1) Ensure SSD crypttab has discard
# -----------------------------
echo "Checking root crypttab entry for discard..."
if ! grep -qE "^${ROOT_MAPPER}[[:space:]]" /etc/crypttab; then
    echo "Root mapper entry was missing from /etc/crypttab. Recreating it."
    printf '%s UUID=%s none discard\n' "$ROOT_MAPPER" "${ROOT_MAPPER#luks-}" | sudo tee -a /etc/crypttab >/dev/null
fi

if ! grep -qE "^${ROOT_MAPPER}[[:space:]].*discard" /etc/crypttab; then
    sudo sed -i -E "/^${ROOT_MAPPER}[[:space:]]/ { /discard/! s/\$/ discard/ }" /etc/crypttab
fi

# -----------------------------
# 2) Set SSD readahead
# -----------------------------
echo "Setting SSD readahead to 8192..."
sudo blockdev --setra 8192 "/dev/mapper/$ROOT_MAPPER"

# -----------------------------
# 3) Set NVMe scheduler & queue
# -----------------------------
echo "Setting NVMe scheduler to mq-deadline and queue depth 128..."
echo mq-deadline | sudo tee /sys/block/$NVME_DEVICE/queue/scheduler
echo 128 | sudo tee /sys/block/$NVME_DEVICE/queue/nr_requests

# -----------------------------
# 4) Persist via udev
# -----------------------------
echo "Writing NVMe udev rules..."
UDEV_DIR="/etc/udev/rules.d"

sudo tee $UDEV_DIR/60-nvme-scheduler.rules > /dev/null <<EOF
ACTION=="add|change", KERNEL=="$NVME_DEVICE", ATTR{queue/scheduler}="mq-deadline"
ACTION=="add|change", KERNEL=="$NVME_DEVICE", ATTR{queue/nr_requests}="128"
EOF

# Do not persist the dm-* readahead tweak via early-boot udev. On this machine
# it runs inside the initramfs, where the expected blockdev path is not reliable
# and only produces boot warnings. Apply readahead live instead.
sudo rm -f $UDEV_DIR/60-readahead.rules

sudo udevadm control --reload
sudo udevadm trigger --type=devices --action=change

# -----------------------------
# 5) Rebuild initramfs
# -----------------------------
echo "Rebuilding initramfs..."
sudo dracut --force

# -----------------------------
# 6) Run fstrim once on SSD
# -----------------------------
echo "Running fstrim on SSD..."
sudo fstrim -v /

echo ""
echo "---------------------------------------------"
echo "✅ SSD optimizations applied."
echo "HDD left untouched."
echo "---------------------------------------------"
echo ""

# -----------------------------
# 7) SSD discard safety check
# -----------------------------
echo "Checking root LUKS discard option..."
if grep -qE "^${ROOT_MAPPER}[[:space:]].*discard" /etc/crypttab; then
    echo "✅ Root crypttab entry contains 'discard'. Safe to reboot."
else
    echo "⚠️ WARNING: Root crypttab entry does NOT contain 'discard'!"
    echo "Please fix /etc/crypttab before rebooting to avoid LUKS boot issues."
    exit 1
fi
echo ""
fi

# -----------------------------
# 8) Audit report
# -----------------------------
echo "Running audit report..."
echo "========================================================"
echo "        FEDORA STORAGE PERFORMANCE AUDIT REPORT"
echo "========================================================"
echo ""

# NVMe SSD
echo "---- NVMe SSD ----"
NVME_FOUND="$(lsblk -dno NAME | grep -w "$NVME_DEVICE" || true)"
if [ -n "$NVME_FOUND" ]; then
    echo "Device: /dev/$NVME_DEVICE"
    echo "Scheduler:   $(cat /sys/block/$NVME_DEVICE/queue/scheduler)"
    echo "Queue Depth: $(cat /sys/block/$NVME_DEVICE/queue/nr_requests)"
else
    echo "NVMe not found."
fi
echo ""

# HDD
echo "---- HDD ----"
HDD_FOUND=""
if [[ -n "$HDD_DEVICE" ]]; then
    HDD_FOUND="$(lsblk -dno NAME | grep -w "$HDD_DEVICE" || true)"
fi
if [ -n "$HDD_FOUND" ]; then
    echo "Device: /dev/$HDD_DEVICE"
    echo "Scheduler:   $(cat /sys/block/$HDD_DEVICE/queue/scheduler)"
    echo "Queue Depth: $(cat /sys/block/$HDD_DEVICE/queue/nr_requests)"
else
    echo "HDD not found."
fi
echo ""

# Readahead
echo "---- Readahead ----"
for mapper in /dev/mapper/luks-*; do
    if [ -b "$mapper" ]; then
        echo "$(basename "$mapper"): $(blockdev --getra "$mapper")"
    fi
done
echo ""

# crypttab
echo "---- crypttab ----"
grep -E 'luks|discard' /etc/crypttab || echo "No relevant entries."
echo ""

# fstab
echo "---- fstab ----"
grep -E 'discard|nvme|sd' /etc/fstab || echo "No discard/device lines found."
echo ""

# GRUB
echo "---- GRUB Kernel Args ----"
grep GRUB_CMDLINE_LINUX /etc/default/grub
echo ""

# AES-NI
echo "---- AES-NI ----"
if grep -qi aes /proc/cpuinfo; then
    echo "AES-NI: Supported"
else
    echo "AES-NI: NOT supported"
fi
if [ -f /etc/modprobe.d/aesni.conf ]; then
    echo "AES-NI override: Enabled"
else
    echo "AES-NI override: Not present"
fi
echo ""

# TRIM timer
echo "---- TRIM Timer ----"
systemctl status fstrim.timer | grep -E 'Loaded|Active'
echo ""

echo "========================================================"
echo "                 AUDIT COMPLETE"
echo "========================================================"
