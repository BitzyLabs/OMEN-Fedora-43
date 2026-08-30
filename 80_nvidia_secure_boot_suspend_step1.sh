#!/usr/bin/env bash
set -euo pipefail

# Fedora 43 OMEN 15 NVIDIA + Secure Boot setup, step 1.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

if rpm -q xorg-x11-drv-nvidia-580xx akmod-nvidia-580xx >/dev/null 2>&1 &&
   modinfo -F version nvidia 2>/dev/null | grep -q '^580\.' &&
   modinfo -F signer nvidia 2>/dev/null | grep -q . &&
   grep -Eq '(^|[[:space:]])mem_sleep_default=s2idle([[:space:]]|$)' /etc/kernel/cmdline 2>/dev/null; then
  echo "NVIDIA Secure Boot + suspend setup already appears configured."
  echo "No changes were needed."
  exit 0
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
step2_path="${script_dir}/81_nvidia_secure_boot_suspend_step2.sh"
repos="fedora,updates,rpmfusion-free,rpmfusion-free-updates,rpmfusion-nonfree,rpmfusion-nonfree-updates,rpmfusion-nonfree-nvidia-driver"
kernel="$(uname -r)"

echo "Installing akmods and matching kernel headers for ${kernel}..."
dnf -y --disablerepo='*' --enablerepo="${repos}" install \
  akmods \
  "kernel-devel-${kernel}"

if [[ ! -f /etc/pki/akmods/certs/public_key.der ]]; then
  echo "Generating the akmods Secure Boot signing key..."
  kmodgenca -a
else
  echo "Reusing the existing akmods Secure Boot signing key."
fi

echo
echo "Importing the akmods signing key into MOK."
echo "Use the password you set here at the blue MOK screen on the next boot."
mokutil --import /etc/pki/akmods/certs/public_key.der

echo
echo "Forcing the proprietary NVIDIA module path for this Pascal GPU..."
install -d -m 0755 /etc/rpm
cat >/etc/rpm/macros.omen-nvidia-closed <<'EOF'
# HP OMEN GTX 1050 Ti Mobile / GP107M is Pascal-era. NVIDIA 595 ignores it.
# Keep akmods on the proprietary module path for this machine.
%_without_kmod_nvidia_detect 1
%_without_kmod_nvidia_580xx_detect 1
EOF

echo "Removing any unsupported generic NVIDIA driver stack before installing 580xx..."
dnf -y --disablerepo='*' --enablerepo="${repos}" remove \
  akmod-nvidia \
  'kmod-nvidia-*' \
  nvidia-settings \
  xorg-x11-drv-nvidia \
  xorg-x11-drv-nvidia-cuda-libs \
  xorg-x11-drv-nvidia-kmodsrc \
  xorg-x11-drv-nvidia-libs \
  xorg-x11-drv-nvidia-power || true

echo "Installing the NVIDIA 580xx legacy driver stack..."
dnf -y --disablerepo='*' --enablerepo="${repos}" install --allowerasing \
  akmod-nvidia-580xx \
  xorg-x11-drv-nvidia-580xx \
  xorg-x11-drv-nvidia-580xx-power \
  xorg-x11-drv-nvidia-580xx-cuda-libs \
  nvidia-settings-580xx

echo
echo "Switching suspend default from deep to s2idle..."
grubby --update-kernel=ALL --args="mem_sleep_default=s2idle"

echo "Installing a suspend hook to reset Intel Wi-Fi around suspend/resume..."
install -d -m 0755 /etc/systemd/system-sleep
cat >/etc/systemd/system-sleep/iwlwifi-reset <<'EOF'
#!/bin/sh
case "$1" in
  pre)
    /usr/sbin/modprobe -r iwlmvm iwlwifi || true
    ;;
  post)
    /usr/sbin/modprobe iwlwifi || true
    ;;
esac
EOF
chmod 0755 /etc/systemd/system-sleep/iwlwifi-reset

for svc in nvidia-hibernate.service nvidia-resume.service nvidia-suspend.service nvidia-powerd.service; do
  systemctl enable "$svc" >/dev/null 2>&1 || true
done

echo
echo "Step 1 complete."
echo "Next:"
echo "1. Reboot."
echo "2. Enroll the MOK key in the blue screen."
echo "3. Log back in and run: sudo bash ${step2_path}"
