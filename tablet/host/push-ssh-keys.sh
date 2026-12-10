#!/usr/bin/env bash
# Runs on the PC. Copies selected SSH keys from ~/.ssh into the chroot user's ~/.ssh.
# Key material is streamed over adb straight into a root-only directory in the chroot
# and merged there by chroot/import-ssh.sh. It is never written to this repo or to
# /data/local/tmp.
#
# Usage: push-ssh-keys.sh [-H host]... PATH...
#   PATH     file or directory relative to ~/.ssh (a matching PATH.pub is included)
#   -H host  also copy that host's known_hosts entries and its Host block from ~/.ssh/config
#
# Example: push-ssh-keys.sh -H github.com id_ed25519
set -euo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

hosts=()
while getopts H: opt; do
    case $opt in
        H) hosts+=("$OPTARG") ;;
        *) die "usage: $0 [-H host]... PATH..." ;;
    esac
done
shift $((OPTIND - 1))
[[ $# -gt 0 ]] || die "usage: $0 [-H host]... PATH..."

IMPORT=$ROOT/root/ssh-import
STAGE=$(mktemp -d)
chmod 700 "$STAGE"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$STAGE/files" "$STAGE/hosts"
for p in "$@"; do
    [[ -e "$HOME/.ssh/$p" ]] || die "Missing ~/.ssh/$p"
    mkdir -p "$STAGE/files/$(dirname "$p")"
    cp -a "$HOME/.ssh/$p" "$STAGE/files/$p"
    if [[ -f "$HOME/.ssh/$p.pub" ]]; then
        cp -a "$HOME/.ssh/$p.pub" "$STAGE/files/$p.pub"
    fi
done

for h in "${hosts[@]}"; do
    ssh-keygen -F "$h" | grep -v '^#' >"$STAGE/hosts/$h.known_hosts" || true
    if [[ -f "$HOME/.ssh/config" ]]; then
        awk -v h="$h" 'tolower($1) == "host" { p = 0; for (i = 2; i <= NF; i++) if ($i == h) p = 1 } p' \
            "$HOME/.ssh/config" >"$STAGE/hosts/$h.config"
    fi
done

root_sh "rm -rf $IMPORT && mkdir -p $IMPORT && chmod 700 $IMPORT"
tar -C "$STAGE" -cf - . | root_stdin "tar -xf - -C $IMPORT"
root_sh "$HELPER_DIR/chroot.sh run /opt/dotfiles-tablet/tablet/chroot/import-ssh.sh"
