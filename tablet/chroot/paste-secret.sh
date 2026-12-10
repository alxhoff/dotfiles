#!/usr/bin/env bash
# Type a local secret into the focused X window (tablet version of
# sway/scripts/paste-secret.sh). Types instead of pasting: urxvt has no Ctrl+V.
# Usage: paste-secret <name>   # reads ~/.config/tablet-secrets/<name>
# Secrets are copied to the tablet by hand and never live in the repo.
set -euo pipefail

name=${1:?secret name required}
file="${XDG_CONFIG_HOME:-$HOME/.config}/tablet-secrets/${name}"
export DISPLAY=${DISPLAY:-:0}

if [[ ! -r "$file" ]]; then
    i3-nagbar -t warning -m "paste-secret: missing $file" >/dev/null 2>&1 &
    exit 1
fi

# Let the modifiers from the key binding (i3 uses --release) clear first.
sleep 0.15
tr -d '\n' <"$file" | xdotool type --clearmodifiers --delay 8 --file -
