#!/usr/bin/env bash
# Open nwg-displays (drag monitors like arandr; Sway + Hyprland).
set -euo pipefail

if ! command -v nwg-displays >/dev/null; then
    notify-send -u critical "Display arranger" "Install: sudo pacman -S nwg-displays"
    exit 1
fi

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

if [[ -z "${SWAYSOCK:-}" ]]; then
    for sock in "${XDG_RUNTIME_DIR}"/sway-ipc.*.sock; do
        [[ -S "$sock" ]] || continue
        export SWAYSOCK="$sock"
        break
    done
fi

if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
    if command -v swaymsg >/dev/null 2>&1 && [[ -n "${SWAYSOCK:-}" ]]; then
        WAYLAND_DISPLAY=$(swaymsg -t get_version 2>/dev/null | python3 -c "
import json, sys
try:
    print(json.load(sys.stdin).get('variables', {}).get('WAYLAND_DISPLAY', 'wayland-1'))
except Exception:
    print('wayland-1')
" 2>/dev/null || echo wayland-1)
        export WAYLAND_DISPLAY
    elif command -v hyprctl >/dev/null 2>&1; then
        export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"
    else
        export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"
    fi
fi

if [[ -z "${SWAYSOCK:-}" && -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" && -z "${NIRI_SOCKET:-}" ]]; then
    notify-send -u critical "Display arranger" "Not in a Wayland session (nwg-displays needs Sway/Hyprland)"
    exit 1
fi

# Detach from waybar — menu actions often lack compositor env and kill children on close.
nohup env SWAYSOCK="${SWAYSOCK:-}" \
    WAYLAND_DISPLAY="${WAYLAND_DISPLAY}" \
    XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR}" \
    HYPRLAND_INSTANCE_SIGNATURE="${HYPRLAND_INSTANCE_SIGNATURE:-}" \
    nwg-displays >>"${XDG_RUNTIME_DIR}/nwg-displays.log" 2>&1 &
disown
