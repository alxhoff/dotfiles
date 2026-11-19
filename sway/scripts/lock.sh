#!/usr/bin/env bash
set -euo pipefail

command -v swaylock >/dev/null || exit 0
if pidof swaylock >/dev/null 2>&1; then
	exit 0
fi

swaylock -f -c 000000

flag="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-needs-refresh"
if [[ -f "$flag" ]]; then
	~/.config/dotfiles/endeavour/displays/apply-display-profile.sh auto || true
	~/.config/ml4w/scripts/refresh-session-layouts.sh || true
	~/.config/sway/scripts/waybar-launch.sh || true
fi
