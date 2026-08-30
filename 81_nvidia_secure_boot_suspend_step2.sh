#!/usr/bin/env bash
set -euo pipefail

# Fedora 43 OMEN 15 NVIDIA + Secure Boot setup, step 2.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

if modinfo -F version nvidia 2>/dev/null | grep -q '^580\.' &&
   modinfo -F signer nvidia 2>/dev/null | grep -q .; then
  echo "Signed NVIDIA module already appears present for the current kernel."
  echo "No changes were needed."
  exit 0
fi

echo "Rebuilding signed NVIDIA 580xx modules for the current kernel..."
akmods --kernels "$(uname -r)" --force --akmod nvidia-580xx

echo "Refreshing initramfs..."
dracut --force

echo
echo "Step 2 complete."
echo "Reboot once more, then verify with:"
echo "  /usr/bin/grep -E 'nvidia|nouveau' /proc/modules"
echo "  modinfo -F signer nvidia"
echo "  cat /sys/power/mem_sleep"
