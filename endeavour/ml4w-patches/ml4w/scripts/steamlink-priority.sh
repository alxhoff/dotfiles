#!/usr/bin/env bash
# Raise CPU/IO priority for running Steam Link processes.
# Negative nice needs permission: add "alxhoff soft nice -10" to /etc/security/limits.d/,
# or install gamemode and launch via steamlink.sh (gamemoderun).
set -euo pipefail

NICE="${STEAMLINK_NICE:--10}"
IONICE_CLASS="${STEAMLINK_IONICE_CLASS:-2}"   # best-effort
IONICE_LEVEL="${STEAMLINK_IONICE_LEVEL:-0}"   # highest within class

steamlink_pids() {
    pgrep -f '(^|/)(usr/bin/steamlink|opt/steamlink/bin/steamlink)( |$)' 2>/dev/null || true
}

boost_pid() {
    local pid=$1
    renice -n "$NICE" -p "$pid" 2>/dev/null \
        || renice -n -5 -p "$pid" 2>/dev/null \
        || renice -n -1 -p "$pid" 2>/dev/null \
        || true
    ionice -c "$IONICE_CLASS" -n "$IONICE_LEVEL" -p "$pid" 2>/dev/null \
        || ionice -c3 -n0 -p "$pid" 2>/dev/null \
        || true
}

main() {
    local pid boosted=0
    while IFS= read -r pid; do
        [[ -n "$pid" ]] || continue
        boost_pid "$pid"
        boosted=$((boosted + 1))
    done < <(steamlink_pids)

    if [[ "$boosted" -gt 0 ]]; then
        echo "boosted $boosted steamlink process(es) (nice=$NICE ionice=$IONICE_CLASS:$IONICE_LEVEL)"
    fi
}

main "$@"
