#!/usr/bin/env bash
# CUPS + network printer discovery (IPP/AirPrint via Avahi).
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BROWSED_CONF=/etc/cups/cups-browsed.conf
MARKER='# dotfiles: auto-create network IPP printers'

log() { echo "printing: $*"; }

if ! command -v pacman >/dev/null; then
    echo "pacman not found" >&2
    exit 1
fi

log "installing packages"
sudo pacman -S --needed --noconfirm \
    cups cups-filters cups-browsed cups-pk-helper system-config-printer avahi nss-mdns

if ! grep -qF "$MARKER" "$BROWSED_CONF" 2>/dev/null; then
    log "enabling network printer auto-discovery in cups-browsed"
    sudo tee -a "$BROWSED_CONF" >/dev/null <<EOF

$MARKER
CreateIPPPrinterQueues All
EOF
fi

log "enabling services"
sudo systemctl enable --now avahi-daemon cups cups-browsed

if grep -q '^hosts:.*mdns' /etc/nsswitch.conf 2>/dev/null; then
    :
elif grep -q '^hosts:' /etc/nsswitch.conf; then
    log "enabling mdns in nsswitch.conf (printer .local names)"
    sudo sed -i 's/^\(hosts:.*\)myhostname/\1mdns_minimal [NOTFOUND=return] myhostname/' /etc/nsswitch.conf
fi

sudo systemctl restart cups cups-browsed avahi-daemon
sleep 2

log "discovered printers:"
lpstat -a 2>/dev/null || true
lpstat -e 2>/dev/null || true

log "done — open a print dialog or run: system-config-printer"
