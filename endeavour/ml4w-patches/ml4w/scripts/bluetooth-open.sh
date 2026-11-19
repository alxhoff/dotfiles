#!/usr/bin/env bash
# Open Blueman (or fall back) after ensuring bluetoothd is running.
set -euo pipefail

ensure_service() {
    if systemctl is-active --quiet bluetooth; then
        return 0
    fi
    if systemctl start bluetooth 2>/dev/null; then
        return 0
    fi
    # May need polkit / sudo for system unit
    if command -v pkexec >/dev/null; then
        pkexec systemctl start bluetooth || true
    fi
}

ensure_service

if command -v blueman-manager >/dev/null; then
    exec blueman-manager
fi

if command -v blueberry >/dev/null; then
    exec blueberry
fi

notify-send -u critical "Bluetooth" "Install a manager: sudo pacman -S blueman"
exit 1
