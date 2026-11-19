#!/usr/bin/env bash
# Focus Steam Link and enable compositor passthrough (Alt+Esc to exit).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=compositor.sh
source "$SCRIPT_DIR/compositor.sh"

focus_steamlink() {
    if compositor_is_sway; then
        for criteria in \
            '[class="steamlink"]' \
            '[class="com.valvesoftware.steamlink"]' \
            '[app_id="com.valvesoftware.SteamLink"]' \
            '[title="Steam Link"]'; do
            if swaymsg "$criteria" focus 2>/dev/null | python3 -c 'import json,sys; print("ok" if json.load(sys.stdin)[0].get("success") else "")' 2>/dev/null | grep -q ok; then
                return 0
            fi
        done
        return 1
    fi

    hyprctl dispatch focuswindow 'class:^(steamlink|com\.valvesoftware\.steamlink)$' 2>/dev/null || true
}

focus_steamlink || true
"$SCRIPT_DIR/steamlink-priority.sh" >/dev/null || true
"$SCRIPT_DIR/passthrough-on.sh"
notify-send -t 5000 'Steam Link game mode' 'Passthrough on, priority boosted. Alt+Esc to exit. Alt+Ctrl+U to ungrab mouse.'
