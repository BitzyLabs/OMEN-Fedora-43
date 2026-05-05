#!/usr/bin/env bash
set -euo pipefail

extensions=(
  "dash-to-panel@jderose9.github.com"
  "clipboard-indicator@tudmotu.com"
  "ShutdownTimer@deminder"
  "save-my-windows@lukastymo.com"
  "disconnect-wifi@kgshank.net"
  "add-to-desktop@tommimon.github.com"
)

if ! command -v gnome-extensions >/dev/null 2>&1; then
  echo "gnome-extensions command not found."
  exit 1
fi

echo "Restoring user GNOME extensions that were disabled before the Fedora 44 upgrade."
echo "gtk4-ding@smedius.gitlab.com is intentionally not restored because it was tied to the previous session freeze."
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
