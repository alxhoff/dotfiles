#!/usr/bin/env bash
# One swayidle instance (idle dim/lock/suspend + before-sleep lock).
# Also starts a locked-session suspend watchdog (15 min wall clock).
set -euo pipefail

WATCH="${HOME}/.config/ml4w/scripts/suspend-while-locked.sh"
if [[ -x "$WATCH" ]] && ! pgrep -f 'suspend-while-locked\.sh' >/dev/null 2>&1; then
	nohup "$WATCH" >/dev/null 2>&1 &
	disown || true
fi

if pidof swayidle >/dev/null 2>&1; then
	exit 0
fi

LOCK="${HOME}/.config/ml4w/scripts/lock-before-sleep.sh"
BRIGHTNESS="${HOME}/.config/ml4w/scripts/brightness-laptop.sh"
# Suspend on idle: locked always (except work dock), or battery if unlocked.
SUSPEND="${HOME}/.config/ml4w/scripts/suspend-if-battery.sh"

# Dim 4m → lock 5m → idle suspend ~20m (≈15m after lock) if still idle.
exec swayidle -w \
	timeout 240 "${BRIGHTNESS} dim" resume "${BRIGHTNESS} restore" \
	timeout 300 "${LOCK}" resume "${BRIGHTNESS} restore" \
	timeout 1200 "${SUSPEND}" \
	before-sleep "${LOCK}"
