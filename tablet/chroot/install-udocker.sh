#!/usr/bin/env bash
# Runs INSIDE the chroot as the normal user. Safe to re-run.
# Installs udocker: runs Docker Hub images without a daemon, via proot.
# Real Docker cannot work here: the kernel has no PID, IPC or user namespaces.
# No docker build, compose or container networking.
set -euo pipefail

VENV=$HOME/.local/share/udocker-venv

python -m venv "$VENV"
"$VENV/bin/pip" install --quiet --upgrade pip udocker
mkdir -p "$HOME/.local/bin"
ln -sfn "$VENV/bin/udocker" "$HOME/.local/bin/udocker"

# Downloads the proot engine into ~/.udocker
"$HOME/.local/bin/udocker" install
"$HOME/.local/bin/udocker" version | head -3
