#!/usr/bin/env bash
# Runs on the PC. Copies the tablet configs plus the shared fish, vim, and git
# configs into the chroot at /opt/dotfiles-tablet, refreshes the Android-side
# helper, installs the Termux launch scripts into Termux's ~/bin, and (if the
# chroot user exists) re-links the configs.
#
# Re-run after any change under tablet/ or to the shared configs.
set -euo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

DEST=$ROOT/opt/dotfiles-tablet
REMOTE_TMP=/data/local/tmp/dotfiles-tablet.tgz
STAGE=$(mktemp -d)
ARCHIVE=$(mktemp --suffix=.tgz)
trap 'rm -rf "$STAGE" "$ARCHIVE"' EXIT

root_sh "test -e $ROOT/usr" || die "No rootfs at $ROOT. Run bootstrap-chroot.sh first."
[[ -f "$REPO/vim/vimrc" ]] || die "vim submodule missing: git submodule update --init vim"

mkdir -p "$STAGE/tablet" "$STAGE/shared/fish" "$STAGE/shared/vim" "$STAGE/shared/git"
cp -r "$TABLET_DIR/config" "$TABLET_DIR/chroot" "$TABLET_DIR/device.env" "$STAGE/tablet/"
# The login key comes from ~/.ssh at sync time; key files are never stored in the repo
AUTHORIZED_KEY=${AUTHORIZED_KEY:-$HOME/.ssh/id_ed25519.pub}
[[ -f "$AUTHORIZED_KEY" ]] || die "Missing $AUTHORIZED_KEY (set AUTHORIZED_KEY)"
mkdir -p "$STAGE/tablet/config/ssh"
cp "$AUTHORIZED_KEY" "$STAGE/tablet/config/ssh/authorized_keys"
cp "$REPO/fish/config.fish" "$STAGE/shared/fish/"
cp "$REPO/vim/vimrc" "$STAGE/shared/vim/"
cp -r "$REPO/vim/vim_runtime" "$REPO/vim/vim" "$STAGE/shared/vim/"
cp "$REPO/git/gitconfig" "$STAGE/shared/git/"
# Wallpaper (shown by xwallpaper from the i3 config): the PC's current waypaper image
# unless TABLET_WALLPAPER is set.
# Images are not stored in the repo.
if [[ -z "${TABLET_WALLPAPER:-}" && -f "$HOME/.config/waypaper/config.ini" ]]; then
    TABLET_WALLPAPER=$(sed -n 's/^wallpaper *= *//p' "$HOME/.config/waypaper/config.ini" | head -1)
    TABLET_WALLPAPER=${TABLET_WALLPAPER/#\~/$HOME}
fi
if [[ -f "${TABLET_WALLPAPER:-}" ]]; then
    cp "$TABLET_WALLPAPER" "$STAGE/wallpaper"
    echo "Wallpaper: $TABLET_WALLPAPER"
fi

tar -C "$STAGE" -czf "$ARCHIVE" .
adb push "$ARCHIVE" "$REMOTE_TMP" >/dev/null
root_sh "rm -rf $DEST && mkdir -p $DEST && tar -xzf $REMOTE_TMP -C $DEST && rm -f $REMOTE_TMP"
echo "Synced configs to /opt/dotfiles-tablet in the chroot."

push_helper
echo "Helper installed at $HELPER_DIR."

if root_sh "test -d $TERMUX_HOME"; then
    root_sh "mkdir -p $TERMUX_HOME/bin && cp $HELPER_DIR/termux/*.sh $TERMUX_HOME/bin/ && chown -R $USER_UID:$USER_UID $TERMUX_HOME/bin && chmod 700 $TERMUX_HOME/bin/*.sh && restorecon -R $TERMUX_HOME/bin"
    echo "Termux scripts installed in ~/bin (start-linux.sh, stop-linux.sh)."
    # Termux:Widget buttons: files in ~/.shortcuts/tasks run in the background
    root_sh "rm -rf $TERMUX_HOME/.shortcuts && cp -r $HELPER_DIR/termux/shortcuts $TERMUX_HOME/.shortcuts && chown -R $USER_UID:$USER_UID $TERMUX_HOME/.shortcuts && chmod -R 700 $TERMUX_HOME/.shortcuts && restorecon -R $TERMUX_HOME/.shortcuts"
    echo "Termux:Widget buttons installed in ~/.shortcuts/tasks (Linux, Linux stop)."
    root_sh "mkdir -p $TERMUX_HOME/.termux && cp $HELPER_DIR/termux/termux.properties $TERMUX_HOME/.termux/ && chown -R $USER_UID:$USER_UID $TERMUX_HOME/.termux && chmod 600 $TERMUX_HOME/.termux/termux.properties && restorecon -R $TERMUX_HOME/.termux"
    echo "Termux settings installed in ~/.termux/termux.properties (reopen Termux to apply)."
else
    echo "Termux has not been opened yet; skipped installing its scripts. Re-run after first launch."
fi

if root_sh "grep -q ^$USER_NAME: $ROOT/etc/passwd"; then
    root_sh "$HELPER_DIR/chroot.sh run /opt/dotfiles-tablet/tablet/chroot/install-configs.sh"
fi
