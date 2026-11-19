#!/usr/bin/env bash
# Waybar JSON: passthrough indicator (Hyprland submap / Sway mode).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=compositor.sh
source "$SCRIPT_DIR/compositor.sh"

active='{"text":" PASSTHROUGH ","tooltip":"Passthrough — Alt+Esc to exit","class":"active"}'
idle='{"text":""}'

if compositor_is_sway; then
    mode=$(swaymsg -t get_binding_state 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin).get("name","default"))' 2>/dev/null \
        || echo default)
    if [[ "$mode" == "passthrough" ]]; then
        printf '%s\n' "$active"
    else
        printf '%s\n' "$idle"
    fi
    exit 0
fi

sub=$(hyprctl submap 2>/dev/null | tr -d '[:space:]')
if [[ "$sub" == "passthrough" ]]; then
    printf '%s\n' "$active"
else
    printf '%s\n' "$idle"
fi
