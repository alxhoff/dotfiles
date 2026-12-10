#!/usr/bin/env bash
# Runs INSIDE the chroot as root. Installs or updates the Cursor editor from the
# official linux-arm64 AppImage (the AUR cursor-bin package is x86_64-only).
#
# The AppImage is unpacked into /opt/cursor instead of mounted, so no FUSE is
# needed. Re-run to update; it does nothing if the installed version is current.
set -euo pipefail

DEST=/opt/cursor
API="https://cursor.com/api/download?platform=linux-arm64&releaseTrack=stable"

pacman -S --needed --noconfirm curl jq gtk3 nss alsa-lib libxss libxkbfile libsecret libnotify xdg-utils

url=$(curl -fsSL "$API" | jq -r .downloadUrl)
[[ "$url" == https://downloads.cursor.com/*.AppImage ]] || { echo "Unexpected download URL: $url" >&2; exit 1; }
version=$(basename "$url" .AppImage)

if [[ -f "$DEST/.version" && "$(cat "$DEST/.version")" == "$version" ]]; then
    echo "Cursor already up to date ($version)"
    exit 0
fi

WORK=$(mktemp -d /var/tmp/cursor.XXXXXX)
trap 'rm -rf "$WORK"' EXIT
echo "Downloading $version"
curl -fL --progress-bar -o "$WORK/cursor.AppImage" "$url"
chmod +x "$WORK/cursor.AppImage"
(cd "$WORK" && ./cursor.AppImage --appimage-extract >/dev/null)

rm -rf "$DEST"
mv "$WORK/squashfs-root" "$DEST"
chmod 755 "$DEST"
echo "$version" >"$DEST/.version"

# Software-rendered X (no GPU), and the Android kernel cannot run Chromium's sandbox
cat >/usr/local/bin/cursor <<'EOF'
#!/bin/sh
exec /opt/cursor/AppRun --no-sandbox --disable-gpu "$@"
EOF
chmod 755 /usr/local/bin/cursor
echo "Installed $version: run 'cursor' (or Alt+i in i3)"
