#!/usr/bin/env bash
# Install system-wide policies owned by dotfiles (requires sudo).
#
# Usage:
#   ./endeavour/install-systemd-policies.sh
#   DRY_RUN=1 ./endeavour/install-systemd-policies.sh
#
set -euo pipefail

DOTFILES_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LOGIND_SRC="$DOTFILES_DIR/endeavour/systemd/logind/99-dotfiles-lid.conf"
LOGIND_DEST_DIR=/etc/systemd/logind.conf.d
LOGIND_DEST="$LOGIND_DEST_DIR/99-dotfiles-lid.conf"
SLEEP_LOCK_SRC="$DOTFILES_DIR/endeavour/systemd/system-sleep/00-dotfiles-lock.sh"
SLEEP_LOCK_DEST=/etc/systemd/system-sleep/00-dotfiles-lock.sh
SLEEP_USB_SRC="$DOTFILES_DIR/endeavour/systemd/system-sleep/10-dotfiles-usb-wake.sh"
SLEEP_USB_DEST=/etc/systemd/system-sleep/10-dotfiles-usb-wake.sh
FREEZE_SRC="$DOTFILES_DIR/endeavour/systemd/suspend.service.d/20-dotfiles-freeze-sessions.conf"
FREEZE_DEST_DIR=/etc/systemd/system/systemd-suspend.service.d
FREEZE_DEST="$FREEZE_DEST_DIR/20-dotfiles-freeze-sessions.conf"
DRY_RUN=${DRY_RUN:-0}

log() { echo "==> $*"; }

[[ -f "$LOGIND_SRC" ]] || {
	echo "missing: $LOGIND_SRC" >&2
	exit 1
}
[[ -f "$SLEEP_LOCK_SRC" ]] || {
	echo "missing: $SLEEP_LOCK_SRC" >&2
	exit 1
}
[[ -f "$SLEEP_USB_SRC" ]] || {
	echo "missing: $SLEEP_USB_SRC" >&2
	exit 1
}
[[ -f "$FREEZE_SRC" ]] || {
	echo "missing: $FREEZE_SRC" >&2
	exit 1
}

active_user_sessions() {
	loginctl list-sessions --no-legend 2>/dev/null | awk '$3 != "greeter" && $4 == "active" { count++ } END { print count + 0 }'
}

install_logind_dropin() {
	if [[ "$DRY_RUN" == 1 ]]; then
		log "would install $LOGIND_DEST"
		return 0
	fi

	sudo install -d -m755 "$LOGIND_DEST_DIR"
	sudo install -m644 "$LOGIND_SRC" "$LOGIND_DEST"
	log "installed $LOGIND_DEST"
}

install_sleep_hooks() {
	if [[ "$DRY_RUN" == 1 ]]; then
		log "would install $SLEEP_LOCK_DEST"
		log "would install $SLEEP_USB_DEST"
		return 0
	fi

	sudo install -d -m755 /etc/systemd/system-sleep
	sudo install -m755 "$SLEEP_LOCK_SRC" "$SLEEP_LOCK_DEST"
	sudo install -m755 "$SLEEP_USB_SRC" "$SLEEP_USB_DEST"
	log "installed $SLEEP_LOCK_DEST (lock before suspend/hibernate)"
	log "installed $SLEEP_USB_DEST (disable USB wake during suspend)"
}

install_freeze_dropin() {
	if [[ "$DRY_RUN" == 1 ]]; then
		log "would install $FREEZE_DEST"
		return 0
	fi

	sudo install -d -m755 "$FREEZE_DEST_DIR"
	sudo install -m644 "$FREEZE_SRC" "$FREEZE_DEST"
	# Same override for related sleep operations.
	for unit in systemd-hibernate systemd-hybrid-sleep systemd-suspend-then-hibernate; do
		sudo install -d -m755 "/etc/systemd/system/${unit}.service.d"
		sudo install -m644 "$FREEZE_SRC" "/etc/systemd/system/${unit}.service.d/20-dotfiles-freeze-sessions.conf"
	done
	sudo systemctl daemon-reload
	log "installed freeze-session overrides (undo nvidia-utils FREEZE_USER_SESSIONS=false)"
}

reload_logind() {
	local active
	active=$(active_user_sessions)

	if [[ "$DRY_RUN" == 1 ]]; then
		log "would reload systemd-logind (active user sessions: $active)"
		return 0
	fi

	if [[ "$active" -gt 0 ]]; then
		log "active graphical session detected — skipping logind restart"
		log "policy file updated; reboot or log out/in to apply if settings do not take effect"
		return 0
	fi

	sudo systemctl restart systemd-logind.service
	log "restarted systemd-logind"
}

install_logind_dropin
install_sleep_hooks
install_freeze_dropin
reload_logind

if [[ "$DRY_RUN" != 1 ]]; then
	busctl get-property org.freedesktop.login1 /org/freedesktop/login1 \
		org.freedesktop.login1.Manager HandleLidSwitchExternalPower 2>/dev/null \
		|| true
fi

log "Done."
