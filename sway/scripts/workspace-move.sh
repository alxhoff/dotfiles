#!/usr/bin/env bash
# Move focused window to workspace N but stay on the current workspace.
# If N is empty/new, create it on the currently focused monitor so the window
# does not disappear onto another output.
set -euo pipefail

ws=${1:?workspace number required}

read -r focused_output has_windows current_ws < <(
	python3 - "$ws" <<'PY'
import json, subprocess, sys

target = int(sys.argv[1])
outs = json.loads(subprocess.check_output(["swaymsg", "-t", "get_outputs"], text=True))
workspaces = json.loads(subprocess.check_output(["swaymsg", "-t", "get_workspaces"], text=True))
tree = json.loads(subprocess.check_output(["swaymsg", "-t", "get_tree"], text=True))

focused = next((o["name"] for o in outs if o.get("focused")), "")
current = next((w["num"] for w in workspaces if w.get("focused")), "")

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

print(f"{focused} {1 if wins else 0} {current}")
PY
)

swaymsg "move container to workspace number ${ws}" >/dev/null || true

# Empty/new: keep that workspace on this monitor, then return focus here.
if [[ "${has_windows}" != "1" && -n "${focused_output}" ]]; then
	swaymsg "[workspace=\"${ws}\"] move workspace to output ${focused_output}" >/dev/null || true
fi

if [[ -n "${current_ws}" ]]; then
	swaymsg "workspace --no-auto-back-and-forth number ${current_ws}" >/dev/null || true
fi
