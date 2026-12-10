#!/usr/bin/env bash
# Runs INSIDE the Arch Linux ARM chroot, as root. Safe to re-run.
# Called automatically by host/sync-configs.sh once the user exists.
# Links the synced configs (from /opt/dotfiles-tablet) into the user's home.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../device.env
. "$HERE/../device.env"

SRC=/opt/dotfiles-tablet
HOME_DIR=$(getent passwd "$USER_NAME" | cut -d: -f6)
[[ -n "$HOME_DIR" ]] || { echo "User $USER_NAME does not exist; run setup-base.sh first." >&2; exit 1; }

link() {
    mkdir -p "$(dirname "$2")"
    ln -sfn "$1" "$2"
    echo "linked $2 -> $1"
}

# Tablet-specific
link "$SRC/tablet/config/i3"          "$HOME_DIR/.config/i3"
link "$SRC/tablet/config/polybar"     "$HOME_DIR/.config/polybar"
link "$SRC/tablet/config/Xresources"  "$HOME_DIR/.Xresources"
link "$SRC/tablet/chroot/start-i3.sh" /usr/local/bin/tablet-i3
link "$SRC/tablet/chroot/paste-secret.sh" /usr/local/bin/paste-secret

# Shared with the PC (same files as the repo root)
link "$SRC/shared/fish/config.fish"   "$HOME_DIR/.config/fish/config.fish"
link "$SRC/tablet/config/fish/conf.d/ssh-agent.fish" "$HOME_DIR/.config/fish/conf.d/tablet-ssh-agent.fish"
link "$SRC/shared/vim/vimrc"          "$HOME_DIR/.vimrc"
link "$SRC/shared/vim/vim_runtime"    "$HOME_DIR/.vim_runtime"
link "$SRC/shared/vim/vim"            "$HOME_DIR/.vim"
link "$SRC/shared/git/gitconfig"      "$HOME_DIR/.gitconfig"

# The user owns the synced tree so vim-plug and coc can write into ~/.vim
chown -R "$USER_NAME:$USER_NAME" "$SRC" "$HOME_DIR"

# SSH: copied, not linked, because the synced tree is user-owned and sshd's
# config must not be writable by the user
if [[ -d /etc/ssh ]]; then
    install -D -m 644 -o root -g root "$SRC/tablet/config/ssh/sshd_config.d/10-tablet.conf" \
        /etc/ssh/sshd_config.d/10-tablet.conf
    ls /etc/ssh/ssh_host_*_key >/dev/null 2>&1 || ssh-keygen -A
    install -d -m 700 -o "$USER_NAME" -g "$USER_NAME" "$HOME_DIR/.ssh"
    install -m 600 -o "$USER_NAME" -g "$USER_NAME" "$SRC/tablet/config/ssh/authorized_keys" \
        "$HOME_DIR/.ssh/authorized_keys"
    echo "sshd config and authorized_keys installed."
fi
echo "Configs linked for $USER_NAME."
