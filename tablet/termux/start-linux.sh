#!/data/data/com.termux/files/usr/bin/bash
# Runs in Termux on the tablet (installed to ~/bin by host/sync-configs.sh).
# Starts the Termux:X11 display, brings it to the front, and launches the i3
# session in the chroot. Blocks until i3 exits.
set -euo pipefail

HELPER=/data/local/tablet-linux/chroot.sh
# Same as X11_DIR in device.env. Not $PREFIX/tmp: Termux empties that when it
# starts fresh (e.g. from the widget), which would delete the live socket.
X11_DIR=$PREFIX/var/run/x11
SOCKET=$X11_DIR/.X11-unix/X0
LOG=$X11_DIR/termux-x11.log
mkdir -p "$X11_DIR/.X11-unix"
chmod 1777 "$X11_DIR/.X11-unix"

# Ask for root before the display covers the screen, so Magisk's prompt is visible
if ! su -t 0 -c true; then
    echo "Root was denied. Grant Termux superuser access in Magisk, then re-run." >&2
    exit 1
fi

# Only sockets with a live listener appear in /proc/net/unix (needs root to read);
# a socket file left by a dead server does not. Match the filesystem socket the
# chroot uses, not Termux:X11's abstract one (listed as @$SOCKET).
x11_alive() { su -t 0 -c "grep -q ' $SOCKET\$' /proc/net/unix"; }

if ! x11_alive; then
    # A server with only its abstract socket is unusable from the chroot
    su -t 0 -c "pkill -f '[c]om.termux.x11.CmdEntryPoint|[t]ermux-x11 com.termux.x11'" 2>/dev/null || true
    sleep 1
    # Mounts the socket dir into the chroot before the server creates its socket
    su -t 0 -c "$HELPER mount"
    rm -f "$SOCKET" "$X11_DIR/.X0-lock"
    TMPDIR=$X11_DIR nohup termux-x11 :0 >"$LOG" 2>&1 &
    for _ in $(seq 40); do
        x11_alive && break
        sleep 0.25
    done
    if ! x11_alive; then
        echo "Termux:X11 did not start. Log: $LOG" >&2
        exit 1
    fi
fi

# As root: Android 15 blocks activity starts from background tasks (the widget),
# even with SYSTEM_ALERT_WINDOW, unless an overlay is showing
su -t 0 -c "am start --user 0 -n com.termux.x11/.MainActivity" >/dev/null 2>&1 || true

# A second tap only brings the running desktop to the front
if su -t 0 -c "$HELPER running"; then
    exit 0
fi

su -t 0 -c "$HELPER session"
