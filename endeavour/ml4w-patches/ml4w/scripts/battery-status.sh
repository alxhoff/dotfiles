#!/usr/bin/env bash
# Waybar custom/battery — sysfs polling (avoids waybar native battery inotify crashes).
set -euo pipefail

BAT="${WAYBAR_BATTERY_BAT:-BAT0}"
SYS="/sys/class/power_supply/${BAT}"

empty() {
	python3 -c 'import json; print(json.dumps({"text": "", "tooltip": "No battery"}))'
}

if [[ ! -d "$SYS" ]]; then
	empty
	exit 0
fi

capacity=$(cat "$SYS/capacity" 2>/dev/null || true)
status=$(cat "$SYS/status" 2>/dev/null || true)

if [[ -z "$capacity" ]]; then
	empty
	exit 0
fi

icons=(' ' ' ' ' ' ' ' ' ')
idx=$(( (capacity * (${#icons[@]} - 1) + 50) / 100 ))
icon="${icons[$idx]}"

case "$status" in
	Charging)
		text=$'  '"${capacity}%"
		cls="charging"
		tooltip="Battery: ${capacity}% (charging)"
		;;
	Full)
		text="${icon}   ${capacity}%"
		cls="full plugged"
		tooltip="Battery: ${capacity}% (full)"
		;;
	*)
		text="${icon}   ${capacity}%"
		cls="discharging"
		tooltip="Battery: ${capacity}% (${status,,})"
		;;
esac

if [[ "$status" != "Charging" && "$capacity" -le 15 ]]; then
	cls="${cls} critical"
elif [[ "$status" != "Charging" && "$capacity" -le 30 ]]; then
	cls="${cls} warning"
fi

export TEXT="$text" TOOLTIP="$tooltip" CLASS="$cls"
python3 <<'PY'
import json, os
payload = {"text": os.environ["TEXT"], "tooltip": os.environ["TOOLTIP"]}
cls = os.environ.get("CLASS", "").strip()
if cls:
    payload["class"] = cls
print(json.dumps(payload))
PY
