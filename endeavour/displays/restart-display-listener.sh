#!/usr/bin/env bash
# Restart display hotplug listener (Hyprland or Sway).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ML4W="${HOME}/.config/ml4w/scripts/compositor.sh"
# shellcheck source=/dev/null
[[ -f "$ML4W" ]] && source "$ML4W"

if compositor_is_sway 2>/dev/null; then
	LISTENER="$SCRIPT_DIR/sway-display-listener.sh"
elif command -v swaymsg >/dev/null 2>&1 && swaymsg -t get_version >/dev/null 2>&1 \
	&& ! { command -v hyprctl >/dev/null && hyprctl version >/dev/null 2>&1; }; then
	LISTENER="$SCRIPT_DIR/sway-display-listener.sh"
else
	LISTENER="$SCRIPT_DIR/hypr-display-listener.sh"
fi

PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.pid"
LOG="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.log"
DEBOUNCE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-debounce.pid"

if [[ -f "$PIDFILE" ]]; then
	old_pid=$(cat "$PIDFILE" 2>/dev/null || true)
	if [[ -n "$old_pid" ]]; then
		kill "$old_pid" 2>/dev/null || true
		pkill -P "$old_pid" 2>/dev/null || true
	fi
fi
pkill -f 'displays/hypr-display-listener.sh' 2>/dev/null || true
pkill -f 'displays/sway-display-listener.sh' 2>/dev/null || true
if [[ -f "$DEBOUNCE" ]]; then
	kill "$(cat "$DEBOUNCE")" 2>/dev/null || true
	rm -f "$DEBOUNCE"
fi
rm -f "$PIDFILE"
for _ in 1 2 3 4 5 6 7 8 9 10; do
	pgrep -f 'displays/(hypr|sway)-display-listener.sh' >/dev/null || break
	sleep 0.2
done
sleep 0.3

nohup "$LISTENER" >>"$LOG" 2>&1 &
disown
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
	if [[ -f "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
		echo "listener started (pid $(cat "$PIDFILE"), log: $LOG)"
		exit 0
	fi
	sleep 0.2
done
echo "listener failed to start — see $LOG" >&2
exit 1
