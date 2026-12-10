#!/usr/bin/env bash
# Runs INSIDE the chroot as the user (launched as /usr/local/bin/tablet-i3).
# Expects the Termux:X11 display on :0, provided by termux/start-linux.sh.
set -euo pipefail

export DISPLAY=:0

# xrdb, xsetroot and feh run from the i3 config: the X server resets (dropping
# resources and the root background) whenever its last client disconnects, so
# anything run here before i3 connects is lost.
exec dbus-run-session -- i3
