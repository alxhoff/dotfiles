#!/data/data/com.termux/files/usr/bin/bash
# Runs in Termux on the tablet. Stops everything in the chroot, unmounts it,
# and shuts down the Termux:X11 display.
set -uo pipefail

HELPER=/data/local/tablet-linux/chroot.sh

su -t 0 -c "$HELPER umount"
# The server shows up as "termux-x11 com.termux.x11 :0" (or by its class name).
# [c]/[t]: keeps pkill -f from matching (and killing) this su shell's own command line.
su -t 0 -c "pkill -f '[c]om.termux.x11.CmdEntryPoint|[t]ermux-x11 com.termux.x11'; am force-stop com.termux.x11" 2>/dev/null || true
rm -f "$PREFIX/var/run/x11/.X11-unix/X0" "$PREFIX/var/run/x11/.X0-lock"

echo "Stopped."
