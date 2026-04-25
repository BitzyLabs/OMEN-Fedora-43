#!/usr/bin/env bash
set -euo pipefail

echo "Rebuilding signed NVIDIA modules for the current kernel..."
akmods --force --rebuild

echo "Refreshing initramfs..."
dracut --force

echo
echo "Step 2 complete."
echo "Reboot once more, then verify with:"
echo "  lsmod | grep -E 'nvidia|nouveau'"
echo "  modinfo -F signer nvidia"
echo "  cat /sys/power/mem_sleep"
