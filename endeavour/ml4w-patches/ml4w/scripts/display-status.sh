#!/usr/bin/env bash
# Waybar custom/display — current display profile + cached dock hint.
# Detect is expensive (forks apply script); cache it so multi-bar polling stays cheap.
set -euo pipefail

STATE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-profile"
DETECT_CACHE="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-detect-cache"
APPLY="${HOME}/.config/dotfiles/endeavour/displays/apply-display-profile.sh"
CACHE_TTL=${DISPLAY_STATUS_DETECT_TTL:-30}

current=$(cat "$STATE" 2>/dev/null || echo unknown)
now=$(date +%s)
detected="?"

if [[ -f "$DETECT_CACHE" ]]; then
	# format: <epoch> <profile>
	read -r cache_ts cache_val <"$DETECT_CACHE" || true
	if [[ -n "${cache_ts:-}" && -n "${cache_val:-}" ]] \
		&& (( now - cache_ts < CACHE_TTL )); then
		detected=$cache_val
	fi
fi

if [[ "$detected" == "?" ]]; then
	# Single-flight: only one bar refreshes detect at a time.
	(
		exec 9>"${DETECT_CACHE}.lock"
		if flock -n 9; then
			val=$("$APPLY" detect 2>/dev/null || echo "?")
			printf '%s %s\n' "$(date +%s)" "$val" >"$DETECT_CACHE"
		fi
	)
	if [[ -f "$DETECT_CACHE" ]]; then
		read -r _ detected <"$DETECT_CACHE" || detected="?"
	fi
fi

case "$current" in
	home) letter=H ;;
	work) letter=W ;;
	laptop) letter=L ;;
	*) letter="?" ;;
esac

icon=$'\uf108' # desktop / display
text=" ${icon} ${letter} "

tooltip="Display: ${current}"
if [[ "$detected" != "?" && "$detected" != skip && "$detected" != "$current" ]]; then
	tooltip="${tooltip} (detected: ${detected})"
fi
tooltip="${tooltip}"$'\n'"Click: profile menu"

export TEXT="$text" TOOLTIP="$tooltip" MISMATCH=
if [[ "$detected" != "?" && "$detected" != skip && "$detected" != "$current" ]]; then
	MISMATCH=1
fi

python3 <<'PY'
import json, os
payload = {"text": os.environ["TEXT"], "tooltip": os.environ["TOOLTIP"]}
if os.environ.get("MISMATCH"):
    payload["class"] = "mismatch"
print(json.dumps(payload))
PY
