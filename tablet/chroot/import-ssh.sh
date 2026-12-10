#!/usr/bin/env bash
# Runs INSIDE the chroot as root, called by host/push-ssh-keys.sh.
# Merges keys staged in /root/ssh-import into the user's ~/.ssh, then deletes
# the staging directory.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../device.env
. "$HERE/../device.env"

SRC=/root/ssh-import
HOME_DIR=$(getent passwd "$USER_NAME" | cut -d: -f6)
SSH_DIR=$HOME_DIR/.ssh
trap 'rm -rf "$SRC"' EXIT

[[ -d "$SRC/files" ]] || { echo "Nothing staged in $SRC" >&2; exit 1; }
install -d -m 700 -o "$USER_NAME" -g "$USER_NAME" "$SSH_DIR"
cp -a "$SRC/files/." "$SSH_DIR/"

for kh in "$SRC"/hosts/*.known_hosts; do
    [[ -s "$kh" ]] || continue
    touch "$SSH_DIR/known_hosts"
    while IFS= read -r line; do
        grep -qxF -- "$line" "$SSH_DIR/known_hosts" || printf '%s\n' "$line" >>"$SSH_DIR/known_hosts"
    done <"$kh"
done

for cfg in "$SRC"/hosts/*.config; do
    [[ -s "$cfg" ]] || continue
    host=$(basename "$cfg" .config)
    touch "$SSH_DIR/config"
    if ! grep -qiE "^[[:space:]]*Host([[:space:]].*)?[[:space:]]$host([[:space:]]|$)" "$SSH_DIR/config"; then
        printf '\n' >>"$SSH_DIR/config"
        cat "$cfg" >>"$SSH_DIR/config"
    fi
done

chown -R "$USER_NAME:$USER_NAME" "$SSH_DIR"
find "$SSH_DIR" -type d -exec chmod 700 {} +
find "$SSH_DIR" -type f -exec chmod 600 {} +
find "$SSH_DIR" -type f \( -name '*.pub' -o -name 'known_hosts*' -o -name authorized_keys \) -exec chmod 644 {} +

echo "SSH keys merged into $SSH_DIR:"
find "$SSH_DIR" -type f -printf '  %P\n' | sort
