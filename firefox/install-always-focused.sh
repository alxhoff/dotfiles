#!/usr/bin/env bash
# Merge firefox/always-focused-user.js into the default Firefox profile's user.js.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SNIPPET="$ROOT/always-focused-user.js"
MARKER="# dotfiles-always-focused"

profiles_ini="${HOME}/.mozilla/firefox/profiles.ini"
[[ -f "$profiles_ini" ]] || {
    echo "No Firefox profiles at $profiles_ini" >&2
    exit 1
}

profile_path() {
    local name=$1
    local path base
    base=$(dirname "$profiles_ini")
    path=$(awk -v "name=$name" '
        $0 ~ "Name=" name { in_sec=1; next }
        in_sec && /^\[/ { in_sec=0 }
        in_sec && /^Path=/ { sub(/^Path=/, ""); print; exit }
    ' "$profiles_ini")
    [[ -z "$path" ]] && return 1
    if [[ "$path" == /* ]]; then
        echo "$path"
    else
        echo "$base/$path"
    fi
}

if [[ -n "${1:-}" ]]; then
    prof=$(profile_path "$1") || {
        echo "Profile not found: $1" >&2
        exit 1
    }
else
    prof=$(profile_path "default-release") || prof=$(profile_path "default") || {
        echo "Could not resolve default-release profile" >&2
        exit 1
    }
fi

userjs="$prof/user.js"
mkdir -p "$prof"
if [[ -f "$userjs" ]] && grep -qF "$MARKER" "$userjs"; then
    echo "Already installed in $userjs"
    exit 0
fi

{
    echo ""
    echo "$MARKER"
    cat "$SNIPPET"
} >>"$userjs"

echo "Appended prefs to $userjs — quit and restart Firefox."