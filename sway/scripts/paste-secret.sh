#!/usr/bin/env bash
# Type contents of a local secret file into the focused window (Wayland/wtype).
# Usage: paste-secret.sh <name>   # reads ~/.config/sway/secrets/<name>
set -euo pipefail

name=${1:?secret name required}
file="${XDG_CONFIG_HOME:-$HOME/.config}/sway/secrets/${name}"

if [[ ! -r "$file" ]]; then
	notify-send -u critical "paste-secret" "Missing ${file}" 2>/dev/null || true
	exit 1
fi

if ! command -v wtype >/dev/null; then
	notify-send -u critical "paste-secret" "Install wtype (pacman -S wtype)" 2>/dev/null || true
	exit 1
fi

# Strip a single trailing newline so tokens paste cleanly.
wtype -- "$(tr -d '\n' <"$file")"
