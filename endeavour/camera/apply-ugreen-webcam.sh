#!/usr/bin/env bash
# Apply V4L2 controls for the UGREEN USB webcam (manual exposure, less blown-out).
# Config: ~/.config/ml4w/ugreen-webcam.env  (see ugreen-webcam.env.example)
set -euo pipefail

CONFIG="${HOME}/.config/ml4w/ugreen-webcam.env"
SCRIPT_DIR=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
EXAMPLE="${SCRIPT_DIR}/ugreen-webcam.env.example"
# Also accept example next to the installed env (link-configs seeds CONFIG)
[[ -f "$EXAMPLE" ]] || EXAMPLE="${HOME}/.config/dotfiles/endeavour/camera/ugreen-webcam.env.example"

if [[ -f "$CONFIG" ]]; then
    # shellcheck disable=SC1090
    source "$CONFIG"
elif [[ -f "$EXAMPLE" ]]; then
    # shellcheck disable=SC1090
    source "$EXAMPLE"
fi

: "${DEVICE_GLOB:=/dev/v4l/by-id/usb-UGREEN_Camera_*_SN*-video-index0}"
: "${AUTO_EXPOSURE:=1}"
: "${EXPOSURE_TIME:=130}"
: "${BACKLIGHT:=0}"
: "${EXPOSURE_DYNAMIC_FRAMERATE:=0}"
: "${GAIN:=0}"
: "${BRIGHTNESS:=0}"
: "${APPLY_RETRIES:=3}"
: "${APPLY_RETRY_SEC:=0.7}"

resolve_device() {
    local d
    shopt -s nullglob
    for d in $DEVICE_GLOB; do
        [[ -e "$d" ]] || continue
        readlink -f "$d"
        shopt -u nullglob
        return 0
    done
    shopt -u nullglob
    return 1
}

apply_once() {
    local dev=$1
    command -v v4l2-ctl >/dev/null 2>&1 || {
        echo "v4l2-ctl not found (pacman -S v4l-utils)" >&2
        return 1
    }

    v4l2-ctl -d "$dev" -c "backlight_compensation=${BACKLIGHT}" 2>/dev/null || true
    v4l2-ctl -d "$dev" -c "exposure_dynamic_framerate=${EXPOSURE_DYNAMIC_FRAMERATE}" 2>/dev/null || true
    v4l2-ctl -d "$dev" -c "auto_exposure=${AUTO_EXPOSURE}" 2>/dev/null || true
    if [[ "$AUTO_EXPOSURE" == "1" ]]; then
        v4l2-ctl -d "$dev" -c "exposure_time_absolute=${EXPOSURE_TIME}" 2>/dev/null || true
    fi
    v4l2-ctl -d "$dev" -c "gain=${GAIN}" 2>/dev/null || true
    v4l2-ctl -d "$dev" -c "brightness=${BRIGHTNESS}" 2>/dev/null || true
}

main() {
    local dev i
    if ! dev=$(resolve_device); then
        echo "UGREEN webcam not present — skip."
        exit 0
    fi

    for ((i = 1; i <= APPLY_RETRIES; i++)); do
        apply_once "$dev"
        [[ "$i" -lt "$APPLY_RETRIES" ]] && sleep "$APPLY_RETRY_SEC"
    done

    if [[ "${1:-}" == --show || "${1:-}" == status ]]; then
        v4l2-ctl -d "$dev" --get-ctrl=auto_exposure,exposure_time_absolute,backlight_compensation,gain,brightness,exposure_dynamic_framerate
    else
        echo "UGREEN webcam: applied exposure=${EXPOSURE_TIME} (manual) on $dev"
    fi
}

main "$@"