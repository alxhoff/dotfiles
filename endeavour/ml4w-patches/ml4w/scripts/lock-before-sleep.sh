#!/usr/bin/env bash
# Lock before systemd suspend/hibernate (lid close, idle suspend, etc.).
# Must return quickly — start the locker in the background and wait until it is running.
set -euo pipefail

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

wait_for_locker() {
	local i
	for i in $(seq 1 30); do
		pidof swaylock hyprlock >/dev/null 2>&1 && return 0
		sleep 0.05
	done
	return 0
}

if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
	command -v hyprlock >/dev/null || exit 0
	pidof hyprlock >/dev/null 2>&1 && exit 0
	hyprlock &
	wait_for_locker
	exit 0
fi

if command -v swaymsg >/dev/null 2>&1 && swaymsg -t get_version >/dev/null 2>&1; then
	command -v swaylock >/dev/null || exit 0
	pidof swaylock >/dev/null 2>&1 && exit 0
	if [[ -z "${SWAYSOCK:-}" ]]; then
		for sock in "${XDG_RUNTIME_DIR}"/sway-ipc.*.sock; do
			[[ -S "$sock" ]] || continue
			export SWAYSOCK="$sock"
			break
		done
	fi
	swaylock -f -c 000000 &
	wait_for_locker
fi
