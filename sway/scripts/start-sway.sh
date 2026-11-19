#!/usr/bin/env bash
# Sway session entry for plasmalogin (does not touch Hyprland).
set -euo pipefail

# Must be a single desktop name so xdg-desktop-portal loads sway-portals.conf.
# (sway;wlroots skips that file → empty Firefox screen-share monitor list)
export XDG_CURRENT_DESKTOP=sway
export XDG_SESSION_TYPE=wayland

SWAY_BIN=sway
if [[ -x "$(command -v swayfx)" ]] && [[ -f "${HOME}/.config/sway/config.d/05-swayfx.conf" ]]; then
    SWAY_BIN=swayfx
fi

exec "$SWAY_BIN" -d
