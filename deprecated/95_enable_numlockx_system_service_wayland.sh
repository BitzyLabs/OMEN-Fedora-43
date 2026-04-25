#!/usr/bin/env bash
set -euo pipefail

cat <<'EOF'
Deprecated script.

This helper installs numlockx as a system service. On this GNOME Wayland
session that approach is not suitable:
- the service fails with 'Error opening display!'
- user-session variants can trigger portal/screencast prompts

Use instead:
- ../60_enable_early_boot_numlock_dracut.sh   for LUKS / early boot NumLock
- GNOME's own remembered NumLock state        for the graphical session

This deprecated script exits without making changes.
EOF

exit 1
