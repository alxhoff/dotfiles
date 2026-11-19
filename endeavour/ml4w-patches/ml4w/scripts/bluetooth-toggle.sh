#!/usr/bin/env bash
# Toggle Bluetooth adapter power (starts bluetoothd if needed).
set -euo pipefail

if ! systemctl is-active --quiet bluetooth; then
    systemctl start bluetooth 2>/dev/null \
        || pkexec systemctl start bluetooth 2>/dev/null \
        || true
    sleep 0.5
fi

powered=$(bluetoothctl show 2>/dev/null | awk -F': ' '/Powered:/ {print tolower($2); exit}')
if [[ "$powered" == "yes" ]]; then
    bluetoothctl power off >/dev/null
    notify-send -t 2000 "Bluetooth" "Powered off"
else
    bluetoothctl power on >/dev/null
    notify-send -t 2000 "Bluetooth" "Powered on"
fi
