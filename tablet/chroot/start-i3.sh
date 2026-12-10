#!/usr/bin/env bash
# Runs INSIDE the chroot as the user (launched as /usr/local/bin/tablet-i3).
# Expects the Termux:X11 display on :0, provided by termux/start-linux.sh.
set -euo pipefail

export DISPLAY=:0

[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources"
xsetroot -solid '#0b0c12' || true

exec dbus-run-session -- i3
