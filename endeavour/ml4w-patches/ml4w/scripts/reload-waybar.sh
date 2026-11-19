#!/usr/bin/env bash
# Reload waybar (Hyprland or Sway).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=compositor.sh
source "$SCRIPT_DIR/compositor.sh"
compositor_hypr_env 2>/dev/null || true

sway_launch="${HOME}/.config/sway/scripts/waybar-launch.sh"
hypr_launch="${HOME}/.config/ml4w/scripts/waybar-launch.sh"

comp=$(compositor_detect)

if [[ "$comp" == sway ]]; then
    if [[ ! -x "$sway_launch" ]]; then
        echo "Sway is running but missing: $sway_launch" >&2
        exit 1
    fi
    if ! swaymsg -t get_version >/dev/null 2>&1; then
        echo "swaymsg could not connect (is SWAYSOCK set?)." >&2
        exit 1
    fi
    "$sway_launch"
elif [[ "$comp" == hyprland ]]; then
    if [[ ! -x "$hypr_launch" ]]; then
        echo "Hyprland is running but missing: $hypr_launch" >&2
        exit 1
    fi
    if ! hyprctl monitors -j >/dev/null 2>&1; then
        echo "hyprctl could not connect." >&2
        exit 1
    fi
    "$hypr_launch"
else
    echo "No supported compositor (Hyprland or Sway) detected." >&2
    echo "On Sway use: ~/.config/sway/scripts/waybar-launch.sh" >&2
    echo "On Hyprland use: ~/.config/ml4w/scripts/waybar-launch.sh" >&2
    exit 1
fi

sleep 0.5
if pgrep -x waybar >/dev/null; then
    notify-send -t 2000 "Waybar" "Reloaded ($comp)" 2>/dev/null || true
else
    logdir="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-waybar"
    [[ "$comp" == sway ]] && logdir="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-waybar-sway"
    notify-send -t 5000 "Waybar" "Failed to start — see ${logdir}/*.log" 2>/dev/null || true
    exit 1
fi