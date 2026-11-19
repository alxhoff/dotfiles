#!/usr/bin/env bash
# Verify always-focused prefs are active in the running Firefox profile (reads prefs.js).
set -euo pipefail

profiles_ini="${HOME}/.mozilla/firefox/profiles.ini"
prof_dir="${1:-}"

if [[ -z "$prof_dir" ]]; then
    prof_dir=$(python3 - "$profiles_ini" <<'PY'
import configparser, os, sys
path = sys.argv[1]
cp = configparser.RawConfigParser()
cp.read(path)
base = os.path.dirname(path)
chosen = None
for sec in cp.sections():
    if cp.get(sec, "Name", fallback="") == "default-release":
        chosen = sec
        break
if not chosen:
    for sec in cp.sections():
        if cp.get(sec, "Default", fallback="0").strip() == "1":
            chosen = sec
            break
if not chosen:
    sys.exit(1)
p = cp.get(chosen, "Path", fallback="")
rel = cp.get(chosen, "IsRelative", fallback="1").strip() == "1"
print(os.path.join(base, p) if rel else p)
PY
)
fi

prefs="${prof_dir}/prefs.js"
[[ -f "$prefs" ]] || {
    echo "No prefs.js at $prefs" >&2
    exit 1
}

check_pref() {
    local key=$1 expected=$2
    local line
    line=$(grep -F "user_pref(\"${key}\"" "$prefs" | tail -1) || true
    if [[ -z "$line" ]]; then
        echo "MISSING  $key (restart Firefox if you only edited user.js)"
        return 1
    fi
    if [[ "$line" == *"\"${expected}\""* ]] || [[ "$line" == *", ${expected});"* ]]; then
        echo "OK       $key = $expected"
        return 0
    fi
    echo "MISMATCH $key — found: $line"
    return 1
}

echo "Profile: $prof_dir"
ok=0
check_pref focusmanager.testmode true || ok=1
check_pref media.block-play-until-in-foreground false || ok=1
check_pref dom.timeout.enable_budget_timer_throttling false || ok=1

if pgrep -x firefox >/dev/null; then
    echo "Firefox is running (prefs.js updates on startup)."
else
    echo "Firefox is not running."
fi

[[ $ok -eq 0 ]] && echo "Always-focused prefs are active." || exit 1