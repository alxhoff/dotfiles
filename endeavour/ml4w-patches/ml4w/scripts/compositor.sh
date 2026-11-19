#!/usr/bin/env bash
# Detect active Wayland compositor (Hyprland vs Sway).

# Cursor/SSH shells often lack HYPRLAND_INSTANCE_SIGNATURE; hyprctl needs it for IPC.
compositor_hypr_env() {
    [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && return 0
    local rt hypr_dir sig
    rt="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    hypr_dir="${rt}/hypr"
    [[ -d "$hypr_dir" ]] || return 1
    for sig in "${hypr_dir}"/*; do
        [[ -d "$sig" ]] || continue
        if [[ -S "${sig}/.socket.sock" ]] || [[ -S "${sig}/.socket2.sock" ]]; then
            export HYPRLAND_INSTANCE_SIGNATURE
            HYPRLAND_INSTANCE_SIGNATURE=$(basename "$sig")
            : "${WAYLAND_DISPLAY:=wayland-1}"
            export WAYLAND_DISPLAY
            return 0
        fi
    done
    return 1
}

compositor_detect() {
    compositor_hypr_env 2>/dev/null || true
    if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
        echo hyprland
    elif command -v swaymsg >/dev/null 2>&1 && swaymsg -t get_version >/dev/null 2>&1; then
        echo sway
    else
        echo none
    fi
}

compositor_is_sway() {
    [[ "$(compositor_detect)" == sway ]]
}

compositor_is_hypr() {
    [[ "$(compositor_detect)" == hyprland ]]
}
