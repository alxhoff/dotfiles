#!/usr/bin/env bash
# Ensure xdg-desktop-portal + wlr ScreenCast work for Firefox screen share.
set -euo pipefail

# Stock sway.desktop sets DesktopNames=sway;wlroots; strip the junk for portals/apps.
export XDG_CURRENT_DESKTOP=sway
export XDG_SESSION_TYPE="${XDG_SESSION_TYPE:-wayland}"

CONF_SRC="${XDG_CONFIG_HOME:-$HOME/.config}/xdg-desktop-portal"
# Same prefs under every name the portal may look up for this session.
if [[ -f "$CONF_SRC/portals.conf" ]]; then
	ln -sfn portals.conf "$CONF_SRC/sway-portals.conf"
	ln -sfn portals.conf "$CONF_SRC/wlroots-portals.conf"
fi

# Stop Hyprland portal in a Sway session (both claim ScreenCast).
systemctl --user stop xdg-desktop-portal-hyprland.service 2>/dev/null || true
systemctl --user reset-failed xdg-desktop-portal-hyprland.service 2>/dev/null || true
systemctl --user mask --runtime xdg-desktop-portal-hyprland.service 2>/dev/null || true

# Push clean desktop name into the user systemd/dbus activation environment.
systemctl --user set-environment \
	XDG_CURRENT_DESKTOP=sway \
	XDG_SESSION_TYPE=wayland \
	WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" \
	DISPLAY="${DISPLAY:-:0}" 2>/dev/null || true

if command -v dbus-update-activation-environment >/dev/null; then
	dbus-update-activation-environment --systemd \
		WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=sway XDG_SESSION_TYPE SWAYSOCK DISPLAY 2>/dev/null || true
fi
systemctl --user import-environment \
	WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE SWAYSOCK DISPLAY 2>/dev/null || true

systemctl --user start sway-session.target 2>/dev/null || true
systemctl --user restart xdg-desktop-portal-wlr.service 2>/dev/null || true
systemctl --user restart xdg-desktop-portal-gtk.service 2>/dev/null || true
systemctl --user restart xdg-desktop-portal.service 2>/dev/null || true

# Fallback if the unit still will not start.
if ! busctl --user status org.freedesktop.portal.Desktop >/dev/null 2>&1; then
	pkill -x xdg-desktop-portal 2>/dev/null || true
	sleep 0.2
	env XDG_CURRENT_DESKTOP=sway /usr/lib/xdg-desktop-portal -r >/dev/null 2>&1 &
	disown || true
fi
