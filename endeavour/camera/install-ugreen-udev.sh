#!/usr/bin/env bash
# Install udev rule + user systemd unit so UGREEN exposure re-applies on plug-in.
# Usage: sudo ./endeavour/camera/install-ugreen-udev.sh
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
RULES_SRC="$ROOT/99-ugreen-webcam.rules"
RULES_DST=/etc/udev/rules.d/99-ugreen-webcam.rules
UNIT_SRC="$ROOT/dotfiles-ugreen-webcam.service"

if [[ $EUID -ne 0 ]]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

REAL_USER=${SUDO_USER:-}
if [[ -z "$REAL_USER" || "$REAL_USER" == root ]]; then
    echo "Could not determine desktop user (SUDO_USER). Abort." >&2
    exit 1
fi
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)
UNIT_DST="${REAL_HOME}/.config/systemd/user/dotfiles-ugreen-webcam.service"

install -m644 "$RULES_SRC" "$RULES_DST"
echo "Installed $RULES_DST"

install -d "$(dirname "$UNIT_DST")"
install -o "$REAL_USER" -g "$REAL_USER" -m644 "$UNIT_SRC" "$UNIT_DST"
echo "Installed $UNIT_DST"

udevadm control --reload-rules
udevadm trigger --subsystem-match=video4linux || true

# Enable user unit so SYSTEMD_USER_WANTS / WantedBy work
sudo -u "$REAL_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$REAL_USER")" \
    systemctl --user daemon-reload
sudo -u "$REAL_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$REAL_USER")" \
    systemctl --user enable --now dotfiles-ugreen-webcam.service || true

echo "Done. Replug the camera or: systemctl --user start dotfiles-ugreen-webcam.service"