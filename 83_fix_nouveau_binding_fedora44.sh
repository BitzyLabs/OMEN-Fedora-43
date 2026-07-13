#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

echo "Writing persistent NVIDIA repair configuration..."
install -d -m 0755 /etc/modprobe.d /etc/dracut.conf.d /etc/rpm

cat > /etc/modprobe.d/blacklist-nouveau.conf <<'EOF'
# HP OMEN Fedora NVIDIA profile.
# Keep nouveau/nova off this NVIDIA GPU so the signed proprietary module binds.
blacklist nouveau
options nouveau modeset=0
blacklist nova_core
blacklist nova_drm
EOF

cat > /etc/modprobe.d/nvidia-drm-modeset.conf <<'EOF'
# Required for modern GNOME Wayland/Xwayland NVIDIA sessions.
options nvidia-drm modeset=1
EOF

cat > /etc/dracut.conf.d/99-omen-nvidia.conf <<'EOF'
# Keep nouveau/nova out of the initramfs and include NVIDIA modules.
omit_drivers+=" nouveau nova_core nova_drm "
force_drivers+=" nvidia nvidia_modeset nvidia_uvm nvidia_drm "
EOF

cat > /etc/rpm/macros.omen-nvidia-closed <<'EOF'
# HP OMEN GTX 1050 Ti Mobile / GP107M is Pascal-era and cannot use nvidia-open.
# RPM Fusion's akmod detector can miss the GPU in the build environment, so force
# the proprietary module tree for this machine.
%_without_kmod_nvidia_detect 1
EOF

echo "Removing current-kernel NVIDIA kmod package if present so akmods rebuilds it..."
current_kernel="$(uname -r)"
rpm -qa "kmod-nvidia-${current_kernel}*" | xargs -r dnf -y remove

echo "Rebuilding signed proprietary NVIDIA kmod for ${current_kernel}..."
akmods --kernels "${current_kernel}" --force --akmod nvidia

echo "Rebuilding initramfs for current kernel..."
dracut --force

echo
echo "NVIDIA boot repair complete."
echo "Reboot, then verify:"
echo "  /usr/bin/grep -E 'nvidia|nouveau' /proc/modules"
echo "  lspci -nnk | /usr/bin/grep -A4 -B2 -i 'vga|3d|nvidia|intel'"
echo "  modinfo -F signer nvidia"
