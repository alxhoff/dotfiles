#!/usr/bin/env bash
# Hotplug listener: debounce, then apply the matching profile (with retries).
set -euo pipefail

DOTFILES_DISPLAYS=${DOTFILES_DISPLAYS:-$HOME/.config/dotfiles/endeavour/displays}
APPLY="$DOTFILES_DISPLAYS/apply-display-profile.sh"
# shellcheck source=endeavour/displays/config.env
source "$DOTFILES_DISPLAYS/config.env"
# shellcheck source=endeavour/displays/lib.sh
source "$DOTFILES_DISPLAYS/lib.sh"

[[ -x "$APPLY" ]] || exit 0

PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.pid"
DEBOUNCE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-debounce.pid"
DEBOUNCE_BURST="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-burst-start"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-apply.lock"
STATE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-profile"
LOG="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-listener.log"
echo $$ >"$PIDFILE"

log() {
	echo "$(date -Iseconds) listener: $*" >>"$LOG"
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

	if [[ "$reason" == monitoradded || "$reason" == monitorremoved ]]; then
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
	local sig sock
	while true; do
		sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
		sock="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr/$sig/.socket2.sock"
		if [[ -S "$sock" ]]; then
			socat -u "UNIX-CONNECT:$sock" - 2>/dev/null | while read -r line; do
				case $line in
				monitoradded*) schedule_apply monitoradded ;;
				monitorremoved*) schedule_apply monitorremoved ;;
				esac
			done
		fi
		sleep 2
	done
}

schedule_apply startup
listen_events
