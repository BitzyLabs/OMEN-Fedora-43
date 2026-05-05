#!/usr/bin/env bash
set -euo pipefail

TARGET_RELEASE=44

require_root() {
  if [[ ${EUID} -ne 0 ]]; then
    echo "Run this with sudo:"
    echo "  sudo bash $0"
    exit 1
  fi
}

disable_repo() {
  local repo_id="$1"
  if dnf repolist --enabled 2>/dev/null | awk '{print $1}' | grep -Fxq "$repo_id"; then
    echo "Disabling repo: $repo_id"
    dnf config-manager setopt "${repo_id}.enabled=0"
  else
    echo "Repo already disabled or absent: $repo_id"
  fi
}

require_root

echo "Preparing Fedora ${TARGET_RELEASE} upgrade for this OMEN Fedora setup."
echo
echo "This keeps the active NextDNS systemd-resolved config intact."
echo "It only disables package repositories that were blocking the Fedora 44 solve."
echo

disable_repo "pgAdmin4"
disable_repo "nextdns"
disable_repo "NetBird"

echo
echo "Running current Fedora upgrade first..."
dnf upgrade --refresh

echo
echo "Downloading Fedora ${TARGET_RELEASE} offline upgrade payload..."
dnf system-upgrade download --releasever="${TARGET_RELEASE}" --best

echo
echo "Fedora ${TARGET_RELEASE} upgrade payload is ready."
echo "Current NVIDIA/Secure Boot recovery script remains available at:"
echo "  /home/bitzy/TuneUPScripts/OMEN-Fedora-43/81_nvidia_secure_boot_suspend_step2.sh"
echo
read -r -p "Reboot into the offline Fedora ${TARGET_RELEASE} upgrade now? [y/N] " answer
case "${answer}" in
  y|Y|yes|YES)
    dnf system-upgrade reboot
    ;;
  *)
    echo "Leaving the downloaded upgrade staged. Reboot later with:"
    echo "  sudo dnf system-upgrade reboot"
    ;;
esac
