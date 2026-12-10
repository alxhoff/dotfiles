#!/usr/bin/env bash
# Runs INSIDE the chroot as the normal user (needs passwordless sudo from setup-base.sh).
# Builds yay from the AUR; makepkg refuses to run as root.
#
# The Android kernel has no SysV IPC, so stock fakeroot (and therefore makepkg)
# fails. fakeroot-tcp (AUR) works; it is bootstrapped with a throwaway build of
# itself, then installed as a real package that replaces fakeroot.
set -euo pipefail
export PATH=$PATH:/usr/bin/site_perl:/usr/bin/vendor_perl:/usr/bin/core_perl

BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT

aur_clone() {
    git clone --depth 1 "https://aur.archlinux.org/$1.git" "$BUILD/$1"
}

sudo pacman -S --needed --noconfirm base-devel git go po4a

if ! fakeroot true 2>/dev/null; then
    echo "==> fakeroot broken here (no SysV IPC); installing fakeroot-tcp"
    aur_clone fakeroot-tcp
    cd "$BUILD/fakeroot-tcp"
    makepkg -so --noconfirm
    src=$(find src -maxdepth 1 -type d -name 'fakeroot*' | head -1)
    (
        cd "$src"
        [[ -x configure ]] || ./bootstrap
        ./configure --prefix="$BUILD/ftcp" --with-ipc=tcp --disable-static
        make -j"$(nproc)"
        make install
    ) >"$BUILD/ftcp-bootstrap.log" 2>&1 || { tail -30 "$BUILD/ftcp-bootstrap.log"; exit 1; }
    PATH="$BUILD/ftcp/bin:$PATH" makepkg -f --noconfirm
    sudo pacman -U --noconfirm --ask=4 ./fakeroot-tcp-*.pkg.tar.*
    fakeroot true
fi

if command -v yay >/dev/null 2>&1; then
    echo "yay already installed: $(yay --version | head -1)"
    exit 0
fi

aur_clone yay
cd "$BUILD/yay"
makepkg -si --noconfirm
yay --version | head -1
