#!/bin/sh
# Lock active graphical sessions before suspend/hibernate (lid close on battery, etc.).
set -eu

lock_uid() {
	uid="$1"
	user=$(id -nu "$uid" 2>/dev/null) || return 0
	home=$(getent passwd "$uid" | cut -d: -f6)
	script="$home/.config/ml4w/scripts/lock-before-sleep.sh"
	runtime="/run/user/$uid"

	[ -x "$script" ] || return 0
	[ -d "$runtime" ] || return 0

	runuser -u "$user" -- env XDG_RUNTIME_DIR="$runtime" "$script" >/dev/null 2>&1 || true
}

case "${1:-}" in
	pre)
		loginctl list-sessions --no-legend 2>/dev/null |
			awk '$3 != "greeter" && $4 == "active" { print $2 }' |
			while read -r uid; do
				lock_uid "$uid"
			done
		;;
esac

exit 0
