#!/usr/bin/env bash
# Install udev rules from endeavour/udev/ and reload.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

if [[ ${EUID:-} -ne 0 ]]; then
	exec sudo "$0" "$@"
fi

install -d -m755 /etc/udev/rules.d
for f in "$SCRIPT_DIR"/*.rules; do
	[[ -f "$f" ]] || continue
	install -m644 "$f" "/etc/udev/rules.d/$(basename "$f")"
	echo "installed /etc/udev/rules.d/$(basename "$f")"
done

udevadm control --reload-rules
udevadm trigger --subsystem-match=usb
echo "udev rules reloaded"
