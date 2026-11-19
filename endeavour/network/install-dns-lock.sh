#!/usr/bin/env bash
# Lock DNS to Google on all ethernet/Wi-Fi profiles; ignore router DHCP DNS
# (home router advertises NordVPN 103.86.* because of the VPN tunnel).
#
#   sudo ./endeavour/network/install-dns-lock.sh
#
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONF_SRC="$SCRIPT_DIR/90-dotfiles-dns-lock.conf"
CONF_DEST=/etc/NetworkManager/conf.d/90-dotfiles-dns-lock.conf

DNS_V4='8.8.8.8 8.8.4.4'

if [[ ${EUID:-} -ne 0 ]]; then
	exec sudo "$0" "$@"
fi

install -d -m755 /etc/NetworkManager/conf.d
install -m644 "$CONF_SRC" "$CONF_DEST"
echo "installed $CONF_DEST"

# Existing profiles (USB docks create new "Wired connection N" over time)
while IFS=: read -r name type; do
	[[ "$type" == "802-3-ethernet" || "$type" == "802-11-wireless" ]] || continue
	nmcli connection modify "$name" \
		ipv4.dns "$DNS_V4" \
		ipv4.ignore-auto-dns yes \
		ipv4.dns-search '' \
		ipv6.ignore-auto-dns yes
	echo "locked DNS on: $name"
done < <(nmcli -t -f NAME,TYPE connection show)

systemctl reload NetworkManager
echo "NetworkManager reloaded"

# Re-apply active connection so resolv.conf updates immediately
active=$(nmcli -t -f NAME,DEVICE,TYPE connection show --active \
	| awk -F: '$3=="802-3-ethernet" || $3=="802-11-wireless" {print $1; exit}')
if [[ -n "${active:-}" ]]; then
	nmcli connection up "$active" >/dev/null
	echo "reactivated: $active"
fi

echo
echo "=== /etc/resolv.conf ==="
cat /etc/resolv.conf
