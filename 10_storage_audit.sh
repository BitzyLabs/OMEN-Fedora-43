#!/bin/bash
# Read-only storage audit for this machine's NVMe/HDD/LUKS layout.

echo "========================================================"
echo "        FEDORA STORAGE PERFORMANCE AUDIT REPORT"
echo "========================================================"
echo ""

# Detect NVMe + HDD devices robustly
NVME=$(lsblk -dno NAME,TYPE | awk '$2=="disk" && $1 ~ /^nvme/ { print $1 }')
HDD=$(lsblk -dno NAME,TYPE | awk '$2=="disk" && $1 ~ /^sd/ { print $1 }')

# ---------------------------------------------
# 1. NVMe SSD Info
# ---------------------------------------------
echo "---- NVMe SSD ----"
if [ -n "$NVME" ]; then
    for dev in $NVME; do
        echo "Device: /dev/$dev"
        echo "Scheduler:   $(cat /sys/block/$dev/queue/scheduler)"
        echo "Queue Depth: $(cat /sys/block/$dev/queue/nr_requests)"
        echo ""
    done
else
    echo "No NVMe devices found."
fi
echo ""

# ---------------------------------------------
# 2. HDD Info
# ---------------------------------------------
echo "---- HDD ----"
if [ -n "$HDD" ]; then
    for dev in $HDD; do
        echo "Device: /dev/$dev"
        echo "Scheduler:   $(cat /sys/block/$dev/queue/scheduler)"
        echo "Queue Depth: $(cat /sys/block/$dev/queue/nr_requests)"
        echo ""
    done
else
    echo "No HDD (sdX) devices found."
fi
echo ""

# ---------------------------------------------
# 3. Readahead (LUKS mappers)
# ---------------------------------------------
echo "---- Readahead Settings ----"
for mapper in $(ls /dev/mapper | grep luks); do
    echo "$mapper: $(blockdev --getra /dev/mapper/$mapper)"
done
echo ""

# ---------------------------------------------
# 4. crypttab discard check
# ---------------------------------------------
echo "---- crypttab discard ----"
grep -E 'luks|discard' /etc/crypttab || echo "No relevant entries."
echo ""

# ---------------------------------------------
# 5. fstab discard check
# ---------------------------------------------
echo "---- fstab discard ----"
grep -E 'discard|nvme|sd' /etc/fstab || echo "No discard/device lines found."
echo ""

# ---------------------------------------------
# 6. GRUB discard check
# ---------------------------------------------
echo "---- GRUB Kernel Args ----"
grep GRUB_CMDLINE_LINUX /etc/default/grub
echo ""

# ---------------------------------------------
# 7. AES-NI Check
# ---------------------------------------------
echo "---- AES-NI Hardware Support ----"
if grep -qi aes /proc/cpuinfo; then
    echo "AES-NI: Supported"
else
    echo "AES-NI: NOT supported"
fi

if [ -f /etc/modprobe.d/aesni.conf ]; then
    echo "AES-NI override: Enabled (/etc/modprobe.d/aesni.conf exists)"
else
    echo "AES-NI override: Not present"
fi
echo ""

# ---------------------------------------------
# 8. TRIM Timer
# ---------------------------------------------
echo "---- TRIM Timer Status ----"
systemctl status fstrim.timer | grep -E 'Loaded|Active'
echo ""

echo "========================================================"
echo "                 AUDIT COMPLETE"
echo "========================================================"
