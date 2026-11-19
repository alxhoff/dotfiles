#!/usr/bin/env bash
# Steam Link grabs the pointer while streaming games. Passthrough does not release that.
# Moving focus to another window usually lets the cursor leave the Steam Link surface.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=compositor.sh
source "$SCRIPT_DIR/compositor.sh"

is_steamlink_class() {
    local cls=${1,,}
    [[ "$cls" == "steamlink" || "$cls" == "com.valvesoftware.steamlink" ]]
}

sway_focused_class() {
    python3 <<'PY'
import json, subprocess

def walk(n):
    if n.get("focused"):
        props = n.get("window_properties") or {}
        print((props.get("class") or n.get("app_id") or "").lower())
        return True
    for ch in (n.get("nodes") or []) + (n.get("floating_nodes") or []):
        if walk(ch):
            return True
    return False

walk(json.loads(subprocess.check_output(["swaymsg", "-t", "get_tree"], text=True)))
PY
}

sway_has_steamlink() {
    python3 <<'PY'
import json, subprocess

def walk(n):
    if n.get("type") in ("con", "floating_con"):
        props = n.get("window_properties") or {}
        cls = (props.get("class") or "").lower()
        app = (n.get("app_id") or "").lower()
        if cls in ("steamlink", "com.valvesoftware.steamlink") or "steamlink" in app:
            print("yes")
            return
    for ch in (n.get("nodes") or []) + (n.get("floating_nodes") or []):
        walk(ch)

walk(json.loads(subprocess.check_output(["swaymsg", "-t", "get_tree"], text=True)))
PY
}

if compositor_is_sway; then
    if [[ "$(sway_has_steamlink)" != "yes" ]]; then
        notify-send -t 4000 'Steam Link' 'No Steam Link window found.'
        exit 1
    fi

    for criteria in '[class="steamlink"]' '[class="com.valvesoftware.steamlink"]' '[title="Steam Link"]'; do
        swaymsg "$criteria" focus 2>/dev/null || true
        break
    done

    for _ in 1 2 3 4; do
        swaymsg focus left 2>/dev/null || true
        if ! is_steamlink_class "$(sway_focused_class)"; then
            notify-send -t 4000 'Mouse released' 'Focus left Steam Link — cursor should move freely.'
            exit 0
        fi
    done
    for _ in 1 2 3 4; do
        swaymsg focus right 2>/dev/null || true
        if ! is_steamlink_class "$(sway_focused_class)"; then
            notify-send -t 4000 'Mouse released' 'Focus left Steam Link — cursor should move freely.'
            exit 0
        fi
    done

    notify-send -t 5000 'Mouse still captive' \
        'Stop streaming or press Alt+Ctrl+F to reset the window. Captive pointer is normal while a game stream has focus.'
    exit 0
fi

if ! hyprctl clients -j | jq -e '.[] | select(.class|test("^(steamlink|com\\.valvesoftware\\.steamlink)$"))' >/dev/null; then
    notify-send -t 4000 'Steam Link' 'No Steam Link window found.'
    exit 1
fi

hyprctl dispatch focuswindow 'class:^(steamlink|com\.valvesoftware\.steamlink)$'
for _ in 1 2 3 4; do
    hyprctl dispatch movefocus l
    if [[ "$(hyprctl activewindow -j | jq -r '.class')" != "steamlink" ]]; then
        notify-send -t 4000 'Mouse released' 'Focus left Steam Link — cursor should move freely.'
        exit 0
    fi
done

for _ in 1 2 3 4; do
    hyprctl dispatch movefocus r
    if [[ "$(hyprctl activewindow -j | jq -r '.class')" != "steamlink" ]]; then
        notify-send -t 4000 'Mouse released' 'Focus left Steam Link — cursor should move freely.'
        exit 0
    fi
done

notify-send -t 5000 'Mouse still captive' \
    'Stop streaming or press Alt+Ctrl+F to reset the window. Captive pointer is normal while a game stream has focus.'
