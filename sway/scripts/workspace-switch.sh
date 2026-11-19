#!/usr/bin/env bash
# i3-style workspace switch for Sway:
# - Workspace with windows → focus it where it already lives
# - New or empty workspace → show it on the currently focused output
set -euo pipefail

ws=${1:?workspace number required}

# Snapshot focused output + whether target already has windows (before switching).
read -r focused_output has_windows < <(
	python3 - "$ws" <<'PY'
import json, subprocess, sys

target = int(sys.argv[1])
outs = json.loads(subprocess.check_output(["swaymsg", "-t", "get_outputs"], text=True))
workspaces = json.loads(subprocess.check_output(["swaymsg", "-t", "get_workspaces"], text=True))
tree = json.loads(subprocess.check_output(["swaymsg", "-t", "get_tree"], text=True))

focused = next((o["name"] for o in outs if o.get("focused")), "")

def window_count(node):
    n = 0
    if node.get("type") == "con" and node.get("pid"):
        n += 1
    for child in node.get("nodes", []) + node.get("floating_nodes", []):
        n += window_count(child)
    return n

def find_workspace(node, name):
    if node.get("type") == "workspace" and str(node.get("name")) == str(name):
        return node
    for child in node.get("nodes", []) + node.get("floating_nodes", []):
        found = find_workspace(child, name)
        if found is not None:
            return found
    return None

match = next((w for w in workspaces if w.get("num") == target), None)
wins = 0
if match is not None:
    node = find_workspace(tree, match.get("name"))
    if node is not None:
        wins = window_count(node)
    else:
        rep = match.get("representation")
        wins = 1 if rep not in (None, "", "null") else 0

print(f"{focused} {1 if wins else 0}")
PY
)

if [[ -z "${focused_output}" ]]; then
	swaymsg "workspace --no-auto-back-and-forth number ${ws}" >/dev/null || true
	exit 0
fi

# Occupied: jump to wherever that workspace already lives.
if [[ "${has_windows}" == "1" ]]; then
	swaymsg "workspace --no-auto-back-and-forth number ${ws}" >/dev/null || true
	exit 0
fi

# New/empty: create/focus on the output that had focus when the key was pressed.
# focus output first so a brand-new workspace is born there; then pull any
# lingering empty workspace off another monitor onto this one.
swaymsg "focus output ${focused_output}" >/dev/null || true
swaymsg "workspace --no-auto-back-and-forth number ${ws}" >/dev/null || true
swaymsg "[workspace=\"${ws}\"] move workspace to output ${focused_output}" >/dev/null || true
swaymsg "workspace --no-auto-back-and-forth number ${ws}" >/dev/null || true
