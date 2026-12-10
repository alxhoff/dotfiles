# No systemd/logind in the chroot: stand in for XDG_RUNTIME_DIR and systemd's
# ssh-agent.socket (some tools look for $XDG_RUNTIME_DIR/ssh-agent.socket).
# /run/user/<uid> is created by device/chroot.sh at mount.
set -q XDG_RUNTIME_DIR; or set -gx XDG_RUNTIME_DIR /run/user/(id -u)

# Keep a working agent (e.g. forwarded over ssh -A); otherwise use the shared one.
# ssh-add exit status 2 means no agent is reachable.
ssh-add -l >/dev/null 2>&1
if test $status -eq 2
    set -gx SSH_AUTH_SOCK $XDG_RUNTIME_DIR/ssh-agent.socket
    ssh-add -l >/dev/null 2>&1
    if test $status -eq 2
        rm -f $SSH_AUTH_SOCK
        ssh-agent -a $SSH_AUTH_SOCK >/dev/null
    end
end
