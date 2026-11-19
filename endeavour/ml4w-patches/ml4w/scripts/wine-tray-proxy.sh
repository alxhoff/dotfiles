#!/usr/bin/env bash
# Keep xembedsniproxy running so legacy Wine tray icons land in Waybar (optional).
set -euo pipefail

LOG="${XDG_STATE_HOME:-$HOME/.local/state}/ml4w/xembedsniproxy.log"

start_proxy() {
    command -v xembedsniproxy >/dev/null 2>&1 || return 0
    if pgrep -x xembedsniproxy >/dev/null 2>&1; then
        return 0
    fi
    mkdir -p "$(dirname "$LOG")"
    nohup xembedsniproxy >>"$LOG" 2>&1 &
    disown
}

case "${1:-start}" in
    start) start_proxy ;;
    stop) pkill -x xembedsniproxy 2>/dev/null || true ;;
    restart) pkill -x xembedsniproxy 2>/dev/null || true; start_proxy ;;
    status)
        if pgrep -x xembedsniproxy >/dev/null 2>&1; then
            echo "xembedsniproxy: running"
        else
            echo "xembedsniproxy: not running"
        fi
        ;;
    *) echo "Usage: wine-tray-proxy.sh [start|stop|restart|status]" >&2; exit 1 ;;
esac