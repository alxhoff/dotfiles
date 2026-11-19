#!/usr/bin/env bash
# Hotplug listener for Sway (same debounce/apply logic as Hyprland).
set -euo pipefail

PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.pid"

if [[ -f "$PIDFILE" ]]; then
	old_pid=$(cat "$PIDFILE" 2>/dev/null || true)
	if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
		echo "$(date -Iseconds) sway-listener: already running (pid $old_pid)" \
			>>"${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.log"
		exit 0
	fi
fi
echo $$ >"$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT

DOTFILES_DISPLAYS=${DOTFILES_DISPLAYS:-$HOME/.config/dotfiles/endeavour/displays}
APPLY="$DOTFILES_DISPLAYS/apply-display-profile.sh"
# shellcheck source=endeavour/displays/config.env
source "$DOTFILES_DISPLAYS/config.env"
# shellcheck source=endeavour/displays/lib.sh
source "$DOTFILES_DISPLAYS/lib.sh"

[[ -x "$APPLY" ]] || exit 0

DEBOUNCE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-debounce.pid"
DEBOUNCE_BURST="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-burst-start"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-apply.lock"
STATE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-profile"
LOG="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.log"

log() {
	echo "$(date -Iseconds) sway-listener: $*" >>"$LOG"
}

cancel_debounce() {
	if [[ -f "$DEBOUNCE" ]]; then
		kill "$(cat "$DEBOUNCE")" 2>/dev/null || true
		rm -f "$DEBOUNCE"
	fi
}

should_apply() {
	local detected=$1
	local current=${2:-}
	[[ "$detected" == skip ]] && return 1
	[[ "$detected" != "$current" ]] && return 0
	apply_needs_refresh "$APPLY"
}

run_apply() {
	(
		exec 9>"$LOCK"
		if ! flock -n 9; then
			log "apply lock busy — skipping"
			exit 0
		fi

		local retries=${HOTPLUG_RETRY_COUNT:-6}
		local delay=${HOTPLUG_RETRY_SEC:-2}
		local attempt=0 detected current

		while ((attempt <= retries)); do
			detected=$(detect_profile_name "$APPLY")
			current=$(cat "$STATE" 2>/dev/null || true)
			log "detect=$detected current=$current attempt=$attempt"
			if should_apply "$detected" "$current"; then
				"$APPLY" auto 2>&1 | tee -a "$LOG"
				exit 0
			fi
			if [[ "$detected" != skip && "$detected" == "$current" ]] \
				&& ! apply_needs_refresh "$APPLY"; then
				log "layout matches $detected — no apply"
				exit 0
			fi
			((attempt++)) || true
			((attempt <= retries)) && sleep "$delay"
		done
		detected=$(detect_profile_name "$APPLY")
		current=$(cat "$STATE" 2>/dev/null || true)
		if should_apply "$detected" "$current"; then
			log "apply still needed — follow-up in 4s"
			(
				sleep 4
				run_apply
			) &
		elif [[ "$detected" == skip ]] && apply_needs_refresh "$APPLY"; then
			log "detect=skip but layout drifted — forcing auto apply"
			"$APPLY" auto 2>&1 | tee -a "$LOG"
		fi
	) &
	wait $! 2>/dev/null || true
}

schedule_apply() {
	local reason=${1:-hotplug}
	local settle

	if [[ "$reason" == output ]]; then
		if debounce_burst_stale "$DEBOUNCE_BURST"; then
			log "hotplug burst timeout — applying now"
			cancel_debounce
			rm -f "$DEBOUNCE_BURST"
			run_apply
			return 0
		fi
		[[ -f "$DEBOUNCE_BURST" ]] || date +%s >"$DEBOUNCE_BURST"
		cancel_debounce
	else
		cancel_debounce
		rm -f "$DEBOUNCE_BURST"
	fi

	settle=$(hotplug_settle_sec "$reason" "$APPLY" "$STATE")
	log "scheduled ($reason, settle=${settle}s)"
	(
		trap 'rm -f "$DEBOUNCE"' EXIT
		sleep "$settle"
		log "debounce fired ($reason)"
		run_apply
	) &
	echo $! >"$DEBOUNCE"
}

listen_events() {
	local subscribe_timeout=${SWAY_SUBSCRIBE_TIMEOUT_SEC:-300}
	while true; do
		log "subscribing to output events (timeout=${subscribe_timeout}s)"
		timeout "$subscribe_timeout" swaymsg -t subscribe -m '["output"]' 2>/dev/null \
			| while read -r _; do
				schedule_apply output
			done || true
		log "subscribe ended — retrying in 2s"
		sleep 2
	done
}

schedule_apply startup
listen_events
