#!/system/bin/sh
# Runs on Android as root, in Magisk's global mount namespace, so every caller
# (adb or Termux) sees the same mounts:
#   su -t 0 -c "/data/local/tablet-linux/chroot.sh <command>"
#
# Commands:
#   mount            mount the chroot (skips anything already mounted)
#   umount           stop every process running in the chroot, then unmount
#   shell            root login shell inside the chroot
#   run CMD [ARG..]  run a command inside the chroot as root
#   session          start the i3 session as USER_NAME (Termux:X11 must be running)
#   running          exit 0 if i3 is running in the chroot
#   restart-services restart sshd and tailscaled (after config changes)
set -e

HERE=$(dirname "$0")
. "$HERE/device.env"

is_mounted() { grep -q " $1 " /proc/mounts; }

do_mount() {
    # /data is nosuid,nodev: rebind the rootfs onto itself with suid,dev so sudo works
    if ! is_mounted "$ROOT"; then
        mount -o bind "$ROOT" "$ROOT"
        mount -o remount,bind,suid,dev "$ROOT"
    fi
    is_mounted "$ROOT/dev" || mount -o bind /dev "$ROOT/dev"
    is_mounted "$ROOT/dev/pts" || mount -o bind /dev/pts "$ROOT/dev/pts"
    # Android has no /dev/shm; this mkdir lands in Android's /dev tmpfs (cleared on reboot)
    mkdir -p "$ROOT/dev/shm"
    is_mounted "$ROOT/dev/shm" || mount -t tmpfs -o mode=1777,size=512M tmpfs "$ROOT/dev/shm"
    is_mounted "$ROOT/proc" || mount -t proc proc "$ROOT/proc"
    is_mounted "$ROOT/sys" || mount -t sysfs sysfs "$ROOT/sys"
    is_mounted "$ROOT/tmp" || mount -t tmpfs -o mode=1777,size=2G tmpfs "$ROOT/tmp"
    # Only the Termux:X11 socket dir is shared (start-linux.sh creates it as the Termux user)
    if [ -d "$X11_DIR/.X11-unix" ]; then
        # A root-owned socket dir stops Termux:X11 from creating its socket
        for d in "$X11_DIR" "$X11_DIR/.X11-unix"; do
            [ "$(stat -c %u "$d")" = "$USER_UID" ] || chown "$USER_UID:$USER_UID" "$d"
        done
        mkdir -p "$ROOT/tmp/.X11-unix"
        is_mounted "$ROOT/tmp/.X11-unix" || mount -o bind "$X11_DIR/.X11-unix" "$ROOT/tmp/.X11-unix"
    fi
    # No logind: provide the user's XDG_RUNTIME_DIR (ssh-agent socket lives here)
    mkdir -p "$ROOT/run/user/$USER_UID"
    chown "$USER_UID:$USER_UID" "$ROOT/run/user/$USER_UID"
    chmod 700 "$ROOT/run/user/$USER_UID"
    start_services
}

# PIDs of every process whose root is the chroot. One ls instead of a readlink
# per process: forking twice for each of ~1000 Android processes takes a minute.
all_chroot_pids() {
    ls -l /proc/[0-9]*/root 2>/dev/null | grep " -> $ROOT\$" | sed 's|.*/proc/\([0-9]*\)/root .*|\1|'
}

chroot_pids() {
    for p in $(all_chroot_pids); do
        comm=
        read -r comm <"/proc/$p/comm" 2>/dev/null || true
        [ "$comm" = "$1" ] && echo "$p"
    done
    return 0
}

chroot_proc_running() { [ -n "$(chroot_pids "$1")" ]; }

# Android's policy rules send all traffic to the Wi-Fi table, so routes that
# OpenVPN adds to main (and its gateway check) are never used. Ahead of those
# rules, look up VPN destinations in main; with no VPN up they fall through.
vpn_route_rules() {
    for net in $VPN_ROUTE_NETS; do
        ip rule | grep -q "to $net lookup main" || ip rule add to "$net" lookup main prio 9000
    done
}

start_services() {
    vpn_route_rules
    if [ -x "$ROOT/usr/bin/sshd" ] && [ -f "$ROOT/etc/ssh/sshd_config.d/10-tablet.conf" ] \
        && ! chroot_proc_running sshd; then
        in_chroot /usr/bin/sshd
    fi
    # Userspace networking: Android owns routing and the VPN slot, so no kernel TUN.
    # Tailnet peers can still reach chroot services such as sshd.
    if [ -x "$ROOT/usr/bin/tailscaled" ] && ! chroot_proc_running tailscaled; then
        mkdir -p "$ROOT/var/lib/tailscale" "$ROOT/run/tailscale"
        nohup chroot "$ROOT" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/bin \
            /usr/bin/tailscaled --tun=userspace-networking \
            --state=/var/lib/tailscale/tailscaled.state \
            --socket=/run/tailscale/tailscaled.sock \
            </dev/null >"$ROOT/var/log/tailscaled.log" 2>&1 &
    fi
}

# Listener processes only: sshd-session children keep open SSH sessions alive.
restart_services() {
    for name in sshd tailscaled; do
        for pid in $(chroot_pids "$name"); do kill "$pid" 2>/dev/null || true; done
    done
    sleep 1
    start_services
}

do_umount() {
    for p in $(all_chroot_pids); do
        kill "$p" 2>/dev/null || true
    done
    sleep 1
    for m in tmp/.X11-unix tmp sys proc dev/shm dev/pts dev; do
        if is_mounted "$ROOT/$m"; then umount -l "$ROOT/$m"; fi
    done
    if is_mounted "$ROOT"; then umount -l "$ROOT"; fi
}

in_chroot() {
    chroot "$ROOT" /usr/bin/env -i \
        HOME=/root TERM="${TERM:-xterm-256color}" LANG=en_US.UTF-8 \
        PATH=/usr/local/sbin:/usr/local/bin:/usr/bin \
        "$@"
}

case "${1:-}" in
    mount)   do_mount ;;
    umount)  do_umount ;;
    shell)   do_mount; in_chroot /bin/bash -l ;;
    run)     shift; do_mount; in_chroot "$@" ;;
    session) do_mount; in_chroot /usr/bin/su -l "$USER_NAME" -c tablet-i3 ;;
    running) chroot_proc_running i3 ;;
    restart-services) do_mount; restart_services ;;
    *)       echo "usage: $0 mount|umount|shell|run CMD [ARG..]|session|running|restart-services" >&2; exit 1 ;;
esac
