# Sourced by the host/ scripts (run on the PC).
# shellcheck shell=bash

TABLET_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
REPO=$(cd "$TABLET_DIR/.." && pwd)
# shellcheck source=../device.env
. "$TABLET_DIR/device.env"

die() { echo "$*" >&2; exit 1; }

# Run one command line as root on the tablet, in Magisk's global mount namespace.
# The whole line is quoted for the remote shell, so '&&' and redirects run as root.
# The argument must not contain single quotes.
root_sh() {
    case "$1" in *"'"*) die "root_sh: single quotes not supported: $1" ;; esac
    adb shell "su -t 0 -c '$1'" </dev/null
}

# Like root_sh, but streams this function's stdin to the remote command (binary-safe).
# Used to move secrets straight into the chroot without temp files on /data/local/tmp.
root_stdin() {
    case "$1" in *"'"*) die "root_stdin: single quotes not supported: $1" ;; esac
    adb shell "su -t 0 -c '$1'"
}

# Push the Android-side helper (chroot.sh + device.env + Termux scripts) to HELPER_DIR.
push_helper() {
    local stage=/data/local/tmp/tablet-linux-helper
    adb shell "rm -rf $stage && mkdir -p $stage/termux" </dev/null
    adb push "$TABLET_DIR/device/chroot.sh" "$TABLET_DIR/device.env" "$stage/" >/dev/null
    adb push "$TABLET_DIR/termux/." "$stage/termux/" >/dev/null
    root_sh "rm -rf $HELPER_DIR && mkdir -p $HELPER_DIR && cp -r $stage/. $HELPER_DIR/ && chown -R 0:0 $HELPER_DIR && chmod -R 700 $HELPER_DIR && rm -rf $stage"
}
