#!/usr/bin/env bash
# While the screen is locked, suspend after LOCK_SUSPEND_SECONDS (default 15 min).
#
# Why: idle suspend is battery-only, and USB/s2idle wake often leaves a locked
# session awake forever on AC. Wall-clock time while locked re-arms after wake.
#
# Work dock: never suspend — stay locked and awake (lid usually closed).
set -euo pipefail

SECONDS_LIMIT=${LOCK_SUSPEND_SECONDS:-900}
POLL=${LOCK_SUSPEND_POLL:-15}
RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
STAMP="${RUNTIME}/dotfiles-locked-since"
PIDFILE="${RUNTIME}/dotfiles-suspend-while-locked.pid"
LOG="${RUNTIME}/dotfiles-suspend-while-locked.log"
WORK_SKIP_LOGGED="${RUNTIME}/dotfiles-work-dock-suspend-skipped"

is_locked() {
	pidof swaylock hyprlock >/dev/null 2>&1
}

log() {
	printf '%s %s\n' "$(date -Iseconds)" "$*" >>"$LOG" 2>/dev/null || true
}

if [[ -f "$PIDFILE" ]]; then
	old=$(<"$PIDFILE" || true)
	if [[ -n "${old:-}" ]] && kill -0 "$old" 2>/dev/null; then
		exit 0
	fi
fi
echo $$ >"$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

log "watcher start (limit=${SECONDS_LIMIT}s)"

while true; do
	if is_locked; then
		if "${HOME}/.config/ml4w/scripts/on-work-dock.sh"; then
			rm -f "$STAMP"
			if [[ ! -f "$WORK_SKIP_LOGGED" ]]; then
				log "work dock — staying locked/awake (no suspend)"
				: >"$WORK_SKIP_LOGGED"
			fi
			sleep "$POLL"
			continue
		fi
		rm -f "$WORK_SKIP_LOGGED"

		now=$(date +%s)
		if [[ ! -f "$STAMP" ]]; then
			echo "$now" >"$STAMP"
			log "locked — timer armed"
		fi
		start=$(<"$STAMP")
		# Stamp from the future (clock skew) → re-arm
		if [[ -z "$start" ]] || (( start > now )); then
			echo "$now" >"$STAMP"
			start=$now
		fi
		elapsed=$((now - start))
		if (( elapsed >= SECONDS_LIMIT )); then
			log "locked ${elapsed}s — suspending"
			rm -f "$STAMP"
			systemctl suspend || true
			# After resume, if still locked a fresh stamp is created next loop.
			sleep 5
		fi
	else
		rm -f "$WORK_SKIP_LOGGED"
		if [[ -f "$STAMP" ]]; then
			log "unlocked — timer cleared"
			rm -f "$STAMP"
		fi
	fi
	sleep "$POLL"
done
