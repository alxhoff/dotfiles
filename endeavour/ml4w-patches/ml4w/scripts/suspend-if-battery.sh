#!/usr/bin/env bash
# Suspend when appropriate for idle timers (swayidle / hypridle).
# - Work dock: stay awake (lock already handled by the 5m idle timer).
# - Always suspend if locked (home/laptop + spurious USB wake on AC).
# - Otherwise only on battery (avoid suspending an unlocked docked session).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Work dock: no suspend / no DPMS — leave screens on behind the lock.
if "$SCRIPT_DIR/on-work-dock.sh"; then
	exit 0
fi

if pidof swaylock hyprlock >/dev/null 2>&1; then
	exec systemctl suspend
fi

if "$SCRIPT_DIR/on-external-power.sh"; then
	[[ "${1:-}" == --notify ]] &&
		notify-send -t 4000 "Power" "Suspend skipped — plugged in and unlocked" 2>/dev/null || true
	exit 0
fi

exec systemctl suspend
