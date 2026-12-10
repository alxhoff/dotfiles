#!/usr/bin/env bash
# Runs on the PC. Extracts the Arch Linux ARM rootfs on the tablet into $ROOT
# and installs the Android-side helper. Refuses to overwrite an existing rootfs.
#
# Prerequisites: adb connected, Magisk root, and the tarball already at
# /data/local/tmp (see tablet/README.md).
set -euo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

TARBALL=/data/local/tmp/ArchLinuxARM-aarch64-latest.tar.gz
BUSYBOX=/data/adb/magisk/busybox

root_sh "test -f $TARBALL" || die "Missing $TARBALL on the tablet. Push it first."
root_sh "test -x $BUSYBOX" || die "Missing $BUSYBOX (Magisk busybox)."
if root_sh "test -e $ROOT/usr"; then
    die "$ROOT already contains a rootfs. Refusing to overwrite."
fi

echo "Extracting $TARBALL to $ROOT (takes a few minutes)..."
root_sh "mkdir -p $ROOT && $BUSYBOX tar -xzf $TARBALL -C $ROOT --numeric-owner"

# The rootfs ships resolv.conf as a symlink into systemd-resolved's runtime dir
root_sh "rm -f $ROOT/etc/resolv.conf && echo nameserver 1.1.1.1 > $ROOT/etc/resolv.conf && echo nameserver 8.8.8.8 >> $ROOT/etc/resolv.conf"

push_helper

echo "Done. Next: tablet/host/sync-configs.sh, then setup-base.sh (tablet/README.md)."
