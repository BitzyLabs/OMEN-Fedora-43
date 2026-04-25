#!/usr/bin/env bash
set -euo pipefail

# Fedora 43 OMEN 15 NVIDIA + Secure Boot setup, step 1.

if [[ "${EUID}" -ne 0 ]]; then
  echo "Run with: sudo bash $0"
  exit 1
fi

if modinfo -F signer nvidia 2>/dev/null | grep -q . &&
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
echo "Installing the NVIDIA driver stack..."
dnf -y --disablerepo='*' --enablerepo="${repos}" install \
  akmod-nvidia \
  xorg-x11-drv-nvidia \
  xorg-x11-drv-nvidia-power \
  nvidia-settings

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
