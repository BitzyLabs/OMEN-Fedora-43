#!/usr/bin/env bash
set -euo pipefail

cat <<'EOF'
Deprecated script.

This file was originally labeled as a NumLock helper, but on this machine it
actually created a systemd service that forced the CPU governor to
'performance'. It did not enable NumLock.

Use instead:
- ../60_enable_early_boot_numlock_dracut.sh   for the LUKS prompt / early boot
- GNOME's own remembered NumLock state         for the graphical session

This deprecated script exits without making changes.
EOF

exit 1
