#!/usr/bin/env bash
# Move focused window to workspace N and follow it.
# - Target empty/new → keep it on the currently focused monitor
# - Target already has windows → join that workspace where it already lives
set -euo pipefail

ws=${1:?workspace number required}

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

# Move the window first.
swaymsg "move container to workspace number ${ws}" >/dev/null || true

if [[ "${has_windows}" == "1" || -z "${focused_output}" ]]; then
	# Occupied target (or unknown output): follow wherever that workspace lives.
	swaymsg "workspace --no-auto-back-and-forth number ${ws}" >/dev/null || true
	exit 0
fi

# Empty/new target: pull workspace onto the monitor we started from, then focus.
swaymsg "[workspace=\"${ws}\"] move workspace to output ${focused_output}" >/dev/null || true
swaymsg "focus output ${focused_output}" >/dev/null || true
swaymsg "workspace --no-auto-back-and-forth number ${ws}" >/dev/null || true
