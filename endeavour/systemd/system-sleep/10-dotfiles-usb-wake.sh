#!/bin/sh
# Disable USB device wakeups around suspend so s2idle is not instantly woken by
# dock keyboard/mouse/LAN (common on AMD ThinkPads with only s2idle available).
set -eu

STATE_DIR=/run/dotfiles-usb-wake
mkdir -p "$STATE_DIR"

case "${1:-}" in
	pre)
		rm -f "$STATE_DIR"/*
		for wake in /sys/bus/usb/devices/*/power/wakeup; do
			[ -f "$wake" ] || continue
			cur=$(cat "$wake" 2>/dev/null) || continue
			[ "$cur" = "enabled" ] || continue
			id=$(echo "$wake" | sed -n 's|.*/devices/\([^/]*\)/power/wakeup|\1|p')
			[ -n "$id" ] || continue
			echo enabled >"$STATE_DIR/$id"
			echo disabled >"$wake" 2>/dev/null || true
		done
		;;
	post)
		for f in "$STATE_DIR"/*; do
			[ -f "$f" ] || continue
			id=$(basename "$f")
			wake="/sys/bus/usb/devices/$id/power/wakeup"
			[ -f "$wake" ] || continue
			echo enabled >"$wake" 2>/dev/null || true
			rm -f "$f"
		done
		;;
esac

exit 0
