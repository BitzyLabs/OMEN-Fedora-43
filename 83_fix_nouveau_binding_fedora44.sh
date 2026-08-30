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
# HP OMEN GTX 1050 Ti Mobile / GP107M is Pascal-era. NVIDIA 595 ignores it.
# Keep akmods on the proprietary module path for this machine.
%_without_kmod_nvidia_detect 1
%_without_kmod_nvidia_580xx_detect 1
EOF

if rpm -q xorg-x11-drv-nvidia-580xx akmod-nvidia-580xx >/dev/null 2>&1; then
  echo "NVIDIA 580xx legacy driver stack is already installed."
else
  echo "Removing unsupported generic NVIDIA driver stack before installing 580xx..."
  dnf -y remove \
    akmod-nvidia \
    'kmod-nvidia-*' \
    nvidia-settings \
    xorg-x11-drv-nvidia \
    xorg-x11-drv-nvidia-cuda-libs \
    xorg-x11-drv-nvidia-kmodsrc \
    xorg-x11-drv-nvidia-libs \
    xorg-x11-drv-nvidia-power || true
fi

echo "Installing/ensuring the full NVIDIA 580xx legacy support set..."
dnf -y install --allowerasing \
  akmod-nvidia-580xx \
  nvidia-settings-580xx \
  xorg-x11-drv-nvidia-580xx \
  xorg-x11-drv-nvidia-580xx-power \
  xorg-x11-drv-nvidia-580xx-cuda-libs

current_kernel="$(uname -r)"
akmod_name="nvidia-580xx"
if ! ls /usr/src/akmods/nvidia-580xx-kmod*.src.rpm >/dev/null 2>&1 && [[ ! -e /usr/src/akmods/nvidia-580xx-kmod.latest ]]; then
  akmod_name="nvidia"
fi

echo "Rebuilding signed NVIDIA ${akmod_name} kmod for ${current_kernel}..."
akmods --kernels "${current_kernel}" --force --akmod "${akmod_name}"

echo "Rebuilding initramfs for current kernel..."
dracut --force

echo
echo "NVIDIA 580xx legacy boot repair complete."
echo "Reboot, then verify:"
echo "  /usr/bin/grep -E 'nvidia|nouveau' /proc/modules"
echo "  lspci -nnk | /usr/bin/grep -A4 -B2 -i 'vga|3d|nvidia|intel'"
echo "  modinfo -F signer nvidia"
