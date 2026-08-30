#!/usr/bin/env bash
set -euo pipefail

config_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/environment.d"
config_file="${config_dir}/90-nvidia-default-offload.conf"

mkdir -p "${config_dir}"
cat >"${config_file}" <<'CONFIG'
# Prefer the NVIDIA dGPU for newly launched GLX/Vulkan apps.
# On this muxless Optimus laptop, the internal panel is still scanned out by Intel/i915.
__NV_PRIME_RENDER_OFFLOAD=1
__GLX_VENDOR_LIBRARY_NAME=nvidia
__VK_LAYER_NV_optimus=NVIDIA_only
CONFIG

systemctl --user set-environment \
  __NV_PRIME_RENDER_OFFLOAD=1 \
  __GLX_VENDOR_LIBRARY_NAME=nvidia \
  __VK_LAYER_NV_optimus=NVIDIA_only 2>/dev/null || true

if command -v dbus-update-activation-environment >/dev/null 2>&1; then
  dbus-update-activation-environment --systemd \
    __NV_PRIME_RENDER_OFFLOAD \
    __GLX_VENDOR_LIBRARY_NAME \
    __VK_LAYER_NV_optimus >/dev/null 2>&1 || true
fi

echo "Default NVIDIA render offload enabled for this user."
echo "Config: ${config_file}"
echo "Log out and back in, or reboot, for the setting to apply consistently to graphical apps."
