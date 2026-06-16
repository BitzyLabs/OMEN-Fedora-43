#!/bin/bash
# System optimization script for Fedora
# 1) ZRAM setup or size tuning
# 2) Switch CPU governor to performance (persistent via systemd)
# Safe, interactive, audits first
# On this machine, the persistent performance governor increases heat and fan noise.
# For the current 32GB RAM configuration, prefer 32_apply_32gb_ram_policy.sh
# unless you explicitly want persistent CPU performance mode.

set -e

# -----------------------------
# CONFIG
# -----------------------------
CPU_GOVERNOR_SERVICE="/etc/systemd/system/cpu-performance.service"

# -----------------------------
# FUNCTIONS
# -----------------------------

get_total_ram() {
    awk '/MemTotal/ {print int($2/1024/1024)}' /proc/meminfo
}

get_cpu_cores() {
    nproc
}

get_cpu_model() {
    awk -F: '/model name/ {print $2; exit}' /proc/cpuinfo | sed 's/^[ \t]*//'
}

get_cpu_governor() {
    cpu0_gov=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo "unknown")
    echo $cpu0_gov
}

get_zram_size() {
    if [ -f /sys/block/zram0/disksize ]; then
        echo $(( $(cat /sys/block/zram0/disksize) / 1024 / 1024 ))
    else
        echo 0
    fi
}

recommend_zram_size() {
    ram_gb=$(get_total_ram)
    rec_mb=$(( ram_gb * 1024 / 2 ))
    [ $rec_mb -gt 16384 ] && rec_mb=16384
    echo $rec_mb
}

ask_confirmation() {
    while true; do
        read -rp "$1 [y/n]: " yn
        case $yn in
            [Yy]*) return 0 ;;
            [Nn]*) return 1 ;;
            *) echo "Please answer y or n." ;;
        esac
    done
}

apply_zram() {
    size_mb=$1
    echo "Applying ZRAM size: ${size_mb}MB..."
    sudo systemctl stop zram-swap || true
    sudo swapoff -a
    echo $((size_mb * 1024 * 1024)) | sudo tee /sys/block/zram0/disksize
    sudo mkswap /dev/zram0
    sudo swapon /dev/zram0
    sudo systemctl enable --now zram-swap || true
    echo "ZRAM applied and activated."
}

apply_cpu_governor() {
    echo "Setting CPU governor to performance for current session..."
    for cpu in /sys/devices/system/cpu/cpu[0-9]*; do
        sudo bash -c "echo performance > $cpu/cpufreq/scaling_governor"
    done
    echo "CPU governor applied."

    # Create persistent systemd service if not exists
    if [ ! -f "$CPU_GOVERNOR_SERVICE" ]; then
        echo "Creating systemd service to enforce performance governor on boot..."
        sudo tee "$CPU_GOVERNOR_SERVICE" > /dev/null <<EOF
[Unit]
Description=Set CPU governor to performance
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/bash -c 'for cpu in /sys/devices/system/cpu/cpu[0-9]*; do echo performance > \$cpu/cpufreq/scaling_governor; done'

[Install]
WantedBy=multi-user.target
EOF
        sudo systemctl daemon-reload
        sudo systemctl enable --now cpu-performance.service
        echo "Systemd service created and enabled."
    else
        echo "Systemd service already exists. CPU governor will persist."
    fi
}

# -----------------------------
# 1) Audit system
# -----------------------------
echo "==================== SYSTEM AUDIT ===================="
echo "CPU Model: $(get_cpu_model)"
echo "CPU Cores: $(get_cpu_cores)"
echo "Current CPU Governor: $(get_cpu_governor)"
echo "Total RAM: $(get_total_ram) GB"
echo "Current ZRAM Size: $(get_zram_size) MB"
if [ "$(get_total_ram)" -ge 28 ]; then
    echo "32GB RAM profile detected. For everyday use, prefer 32_apply_32gb_ram_policy.sh over persistent CPU performance mode."
fi
if [ -r /sys/class/power_supply/ADP1/online ]; then
    ac_online=$(cat /sys/class/power_supply/ADP1/online)
    battery_status=$(cat /sys/class/power_supply/BAT0/status 2>/dev/null || echo "unknown")
    battery_capacity=$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo "unknown")
    echo "AC Adapter Online: $ac_online"
    echo "Battery Status: $battery_status (${battery_capacity}%)"
    if [ "$ac_online" = "0" ]; then
        echo "WARNING: AC power is not currently accepted by the OS. Avoid persistent performance mode until charger detection is fixed."
    fi
fi

# -----------------------------
# 2) Recommend Tweaks
# -----------------------------
echo ""
echo "================== RECOMMENDATIONS =================="
recommend_zram=$(recommend_zram_size)
current_zram=$(get_zram_size)
current_governor=$(get_cpu_governor)

if [ $current_zram -lt $recommend_zram ]; then
    echo "ZRAM should be increased to $recommend_zram MB (currently $current_zram MB)."
    zram_needed=true
else
    echo "ZRAM size is already optimal ($current_zram MB)."
    zram_needed=false
fi

if [ "$current_governor" != "performance" ]; then
    echo "CPU governor should be switched to 'performance' (currently $current_governor)."
    cpu_needed=true
else
    echo "CPU governor is already 'performance'."
    cpu_needed=false
fi

# -----------------------------
# 3) Ask user confirmation
# -----------------------------
if ! $zram_needed && ! $cpu_needed; then
    echo ""
    echo "✅ System is already optimized. No changes needed."
    exit 0
fi

echo ""
echo "Ready to apply recommended optimizations."

ask_confirmation "Do you want to apply these tweaks?" || { echo "Aborting changes."; exit 0; }

# -----------------------------
# 4) Apply Tweaks
# -----------------------------
if $zram_needed; then
    apply_zram $recommend_zram
fi

if $cpu_needed; then
    apply_cpu_governor
fi

echo ""
echo "================== OPTIMIZATION COMPLETE =================="
echo "✅ ZRAM Size: $(get_zram_size) MB"
echo "✅ CPU Governor: $(get_cpu_governor)"
echo "✅ CPU governor will persist across reboots via systemd service"
echo "==========================================================="
