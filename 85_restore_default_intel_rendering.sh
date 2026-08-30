#!/usr/bin/env bash
set -euo pipefail

config_file="${XDG_CONFIG_HOME:-${HOME}/.config}/environment.d/90-nvidia-default-offload.conf"

rm -f "${config_file}"

systemctl --user unset-environment \
  __NV_PRIME_RENDER_OFFLOAD \
  __GLX_VENDOR_LIBRARY_NAME \
  __VK_LAYER_NV_optimus 2>/dev/null || true

if command -v dbus-update-activation-environment >/dev/null 2>&1; then
  dbus-update-activation-environment --systemd \
    __NV_PRIME_RENDER_OFFLOAD \
    __GLX_VENDOR_LIBRARY_NAME \
    __VK_LAYER_NV_optimus >/dev/null 2>&1 || true
fi

echo "Default NVIDIA render offload disabled for this user."
echo "Removed: ${config_file}"
echo "Log out and back in, or reboot, for the setting to fully clear from graphical apps."
