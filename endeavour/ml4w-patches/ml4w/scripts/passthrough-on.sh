#!/usr/bin/env bash
# Enter passthrough without toggling off if already active.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=compositor.sh
source "$SCRIPT_DIR/compositor.sh"

if compositor_is_sway; then
    mode=$(swaymsg -t get_binding_state 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin).get("name","default"))' 2>/dev/null \
        || echo default)
    [[ "$mode" == "passthrough" ]] && exit 0
    exec swaymsg mode passthrough
fi

sub=$(hyprctl submap 2>/dev/null | tr -d '[:space:]')
[[ "$sub" == "passthrough" ]] && exit 0

exec "$SCRIPT_DIR/passthrough-toggle.sh"
