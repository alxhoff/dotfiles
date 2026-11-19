#!/usr/bin/env bash
# Exit 0 when the current display profile is the work dock.
set -euo pipefail

state="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-display-profile"
if [[ -f "$state" ]]; then
	[[ "$(tr -d '[:space:]' <"$state")" == work ]] && exit 0
fi

apply="${HOME}/.config/dotfiles/endeavour/displays/apply-display-profile.sh"
[[ -x "$apply" ]] || apply="${HOME}/git/Github/dotfiles/endeavour/displays/apply-display-profile.sh"
if [[ -x "$apply" ]]; then
	detected=$("$apply" detect 2>/dev/null || true)
	detected=${detected//$'\n'/}
	[[ "$detected" == work ]] && exit 0
fi

exit 1
