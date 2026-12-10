#!/usr/bin/env bash
# Runs INSIDE the Arch Linux ARM chroot, as root. Safe to re-run.
# From the PC:
#   adb shell "su -t 0 -c '/data/local/tablet-linux/chroot.sh run /opt/dotfiles-tablet/tablet/chroot/setup-base.sh'"
#
# Removes the kernel packages (useless in a chroot), initialises pacman, updates,
# installs packages.list, sets locale/timezone/hosts, and creates the user with the
# Termux uid plus Android network groups.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../device.env
. "$HERE/../device.env"

# The generic rootfs ships a kernel; upgrading it would try to build an initramfs
kernel_pkgs=$(pacman -Qq | grep -E '^(linux-aarch64|linux-firmware.*)$' || true)
if [[ -n "$kernel_pkgs" ]]; then
    # shellcheck disable=SC2086
    pacman -Rdd --noconfirm $kernel_pkgs
fi

# The Android kernel has no Landlock, and the alpm download user lacks Android's
# network groups, so pacman 7's download sandbox cannot work here
sed -i 's/^DownloadUser/#DownloadUser/' /etc/pacman.conf

# /tmp is Termux's tmp (bind mount): pacman's systemd-tmpfiles hook would chown it
# to root and recreate .X11-unix, after which Termux:X11 cannot create its socket
mkdir -p /etc/tmpfiles.d
for f in tmp.conf x11.conf systemd-tmp.conf; do
    ln -sfn /dev/null "/etc/tmpfiles.d/$f"
done
grep -q '^DisableSandbox' /etc/pacman.conf || sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf

pacman-key --init
pacman-key --populate archlinuxarm
pacman -Syu --noconfirm
# shellcheck disable=SC2046
pacman -S --needed --noconfirm $(grep -vE '^[[:space:]]*(#|$)' "$HERE/packages.list")

# Locale, timezone, hosts
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo 'LANG=en_US.UTF-8' > /etc/locale.conf
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
grep -q '127.0.0.1[[:space:]]*localhost' /etc/hosts 2>/dev/null || echo '127.0.0.1 localhost' >> /etc/hosts

# Android network groups (AID values). Android gives apps with internet
# permission the inet group; matching it keeps sockets working for the user.
for entry in inet:3003 net_raw:3004 net_admin:3005; do
    name=${entry%%:*}
    gid=${entry##*:}
    getent group "$name" >/dev/null || groupadd -g "$gid" "$name"
done

# User: same uid as the Termux app (see device.env)
getent group "$USER_NAME" >/dev/null || groupadd -g "$USER_UID" "$USER_NAME"
if ! id "$USER_NAME" >/dev/null 2>&1; then
    useradd -m -u "$USER_UID" -g "$USER_NAME" -s /usr/bin/fish "$USER_NAME"
fi
usermod -aG wheel,inet,net_raw "$USER_NAME"

sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers
printf '%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$USER_NAME" >/etc/sudoers.d/10-nopasswd
chmod 440 /etc/sudoers.d/10-nopasswd
visudo -cf /etc/sudoers.d/10-nopasswd >/dev/null

echo "Base setup done. Set the password with: passwd $USER_NAME"
