#!/usr/bin/env bash
set -euo pipefail

extensions=(
  "add-to-desktop@tommimon.github.com"
  "ShutdownTimer@deminder"
  "clipboard-indicator@tudmotu.com"
  "dash-to-dock@micxgx.gmail.com"
  "drive-menu@gnome-shell-extensions.gcampax.github.com"
  "burn-my-windows@schneegans.github.com"
  "CoverflowAltTab@palatis.blogspot.com"
  "todoit@wassimbj.github.io"
  "monitor@astraext.github.io"
  "background-logo@fedorahosted.org"
  "places-menu@gnome-shell-extensions.gcampax.github.com"
)

if ! command -v gnome-extensions >/dev/null 2>&1; then
  echo "gnome-extensions command not found."
  exit 1
fi

echo "Restoring the known-working GNOME extension set for this Fedora 44 install."
echo "gtk4-ding@smedius.gitlab.com is intentionally not restored because it was tied to a previous session freeze."
echo "ding@rastersoft.com is intentionally not restored because it caused high CPU after boot."
echo "Older panel/session extensions dash-to-panel, save-my-windows, and disconnect-wifi are also not restored by this script."
echo

for extension in "${extensions[@]}"; do
  if gnome-extensions list | grep -Fxq "${extension}"; then
    echo "Enabling: ${extension}"
    gnome-extensions enable "${extension}" || true
  else
    echo "Extension not installed, skipping: ${extension}"
  fi
done

echo
echo "Enabled extensions now:"
gnome-extensions list --enabled
