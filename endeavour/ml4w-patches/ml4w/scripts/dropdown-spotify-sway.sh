#!/usr/bin/env bash
# Guake-style dropdown Spotify for Sway.
# Spotify is often X11-only: use xdotool when it is not in the sway tree.
set -euo pipefail

CONFIG="${HOME}/.config/ml4w/dropdown-spotify.env"
[[ -f "$CONFIG" ]] && source "$CONFIG"

DISPLAY_CONFIG="${HOME}/.config/dotfiles/endeavour/displays/config.env"
[[ -f "$DISPLAY_CONFIG" ]] && source "$DISPLAY_CONFIG"

: "${DROPDOWN_CLASS:=spotify}"
: "${DROPDOWN_SIZE:=100% 100%}"
: "${DROPDOWN_MOVE:=0 0}"
: "${DROPDOWN_MARGIN:=12}"
: "${DROPDOWN_RESERVED_TOP:=82}"
: "${DROPDOWN_MARK:=dropdown-spotify}"
: "${SPOTIFY_PRELOAD:=/usr/local/lib/spotify-adblock.so}"

export DROPDOWN_CLASS DROPDOWN_SIZE DROPDOWN_MOVE DROPDOWN_MARGIN DROPDOWN_RESERVED_TOP \
    DROPDOWN_MARK SPOTIFY_PRELOAD WAYBAR_PRIMARY_PATTERN WORK_WAYBAR_PRIMARY_PATTERN

python3 - "${1:-toggle}" <<'PY'
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

action = sys.argv[1]
spotify_token = os.environ["DROPDOWN_CLASS"].lower()
spotify_mark = os.environ["DROPDOWN_MARK"]
preload = os.environ.get("SPOTIFY_PRELOAD", "/usr/local/lib/spotify-adblock.so")
state_file = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "dotfiles-dropdown-spotify.state"


def sway(*args):
    subprocess.run(["swaymsg", *args], check=False, capture_output=True)


def tree():
    return json.loads(subprocess.check_output(["swaymsg", "-t", "get_tree"], text=True))


def walk(node):
    yield node
    for ch in node.get("nodes") or []:
        yield from walk(ch)
    for ch in node.get("floating_nodes") or []:
        yield from walk(ch)


def xdotool(*args):
    try:
        return subprocess.check_output(["xdotool", *args], text=True, stderr=subprocess.DEVNULL).strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return ""


def x11_search():
    wids = []
    for klass in ("Spotify", "spotify"):
        for spec in (["search", "--class", klass], ["search", "--name", klass]):
            out = xdotool(*spec)
            if out:
                wids.extend(int(x) for x in out.split() if x.isdigit())
    seen = set()
    unique = []
    for wid in wids:
        if wid not in seen:
            seen.add(wid)
            unique.append(wid)
    return unique


def x11_area(wid):
    out = xdotool("getwindowgeometry", "--shell", str(wid))
    vals = dict(re.findall(r"^(WIDTH|HEIGHT)=(\d+)", out, re.M))
    w = int(vals.get("WIDTH", 0))
    h = int(vals.get("HEIGHT", 0))
    return w * h


def x11_pick(wids):
    if not wids:
        return None
    main = [w for w in wids if x11_area(w) >= 400 * 300]
    pool = main or wids
    return max(pool, key=lambda w: (x11_area(w), w))


def sway_x11_wids():
    wids = set()
    for node in walk(tree()):
        if not is_window_node(node):
            continue
        wid = node.get("window")
        if wid:
            wids.add(int(wid))
    return wids


def find_by_id(cid):
    want = int(cid)
    for node in walk(tree()):
        if node.get("id") == want:
            return node
    return None


def is_window_node(node):
    return node.get("type") in ("con", "floating_con")


def find_by_mark(name):
    for node in walk(tree()):
        if not is_window_node(node):
            continue
        if name in (node.get("marks") or []):
            return node
    return None


def token_match(node, token):
    """Match Spotify by app_id/class only — never by title.

    Title matching falsely grabs Firefox tabs that mention "spotify"
    (e.g. the spotify-adblock GitHub page).
    """
    if not is_window_node(node):
        return False
    token = token.lower()
    app_id = (node.get("app_id") or "").lower()
    props = node.get("window_properties") or {}
    klass = (props.get("class") or "").lower()
    instance = (props.get("instance") or "").lower()
    return token == app_id or token == klass or token == instance


def find_sway(mark_name=None, stored_id=None):
    if stored_id:
        hit = find_by_id(stored_id)
        # Stored ids go stale across restarts; reject non-Spotify windows.
        if hit and (spotify_mark in (hit.get("marks") or []) or token_match(hit, spotify_token)):
            return hit
    if mark_name:
        hit = find_by_mark(mark_name)
        if hit and token_match(hit, spotify_token):
            return hit
        # Stale mark on the wrong window — drop it.
        if hit:
            sway(f"[con_id={hit['id']}]", "unmark", mark_name)
    best = None
    for node in walk(tree()):
        if not token_match(node, spotify_token):
            continue
        rect = node.get("rect") or {}
        area = rect.get("width", 0) * rect.get("height", 0)
        if best is None or area > best[0]:
            best = (area, node)
    return best[1] if best else None


def read_state():
    if not state_file.exists():
        return "hidden", "none", None
    parts = state_file.read_text().split()
    st = parts[0] if parts else "hidden"
    mode = parts[1] if len(parts) > 1 else "none"
    sid = parts[2] if len(parts) > 2 and parts[2] not in ("0", "-") else None
    if sid is not None:
        sid = int(sid)
    return st, mode, sid


def write_state(st, mode, spotify_ref=None):
    s = "0" if spotify_ref is None else str(spotify_ref)
    state_file.write_text(f"{st} {mode} {s}\n")


def monitor_desc(mon):
    return f"{mon.get('make', '')} {mon.get('model', '')}".strip()


def focused_monitor():
    outputs = json.loads(subprocess.check_output(["swaymsg", "-t", "get_outputs"], text=True))
    for o in outputs:
        if o.get("focused") and o.get("active"):
            return o
    return pick_monitor()


def pick_monitor():
    profile = ""
    state_path = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "dotfiles-display-profile"
    if state_path.exists():
        profile = state_path.read_text().strip()
    patterns = []
    if profile == "work":
        patterns.append(os.environ.get("WORK_WAYBAR_PRIMARY_PATTERN", ""))
    patterns.append(os.environ.get("WAYBAR_PRIMARY_PATTERN", ""))
    patterns.append(os.environ.get("WORK_WAYBAR_PRIMARY_PATTERN", ""))
    seen = set()
    ordered = []
    for p in patterns:
        p = p.strip()
        if p and p not in seen:
            seen.add(p)
            ordered.append(p)
    outputs = json.loads(subprocess.check_output(["swaymsg", "-t", "get_outputs"], text=True))
    active = [o for o in outputs if o.get("active")]
    for pattern in ordered:
        hit = next((o for o in active if pattern in monitor_desc(o)), None)
        if hit:
            return hit
    if not active:
        return None
    return max(active, key=lambda o: o["rect"]["width"] * o["rect"]["height"])


def focus_monitor(mon):
    if not mon:
        return
    sway("focus", "output", mon["name"])


def pct(token, base):
    token = token.strip()
    if token.endswith("%"):
        return int(base * float(token[:-1]) / 100)
    return int(token)


def point_on_monitor(mon, x, y):
    rect = mon["rect"]
    return (
        rect["x"] <= x < rect["x"] + rect["width"]
        and rect["y"] <= y < rect["y"] + rect["height"]
    )


def infer_work_area(mon):
    """Match tiled window bounds on this output (waybar + gaps included)."""
    oy = mon["rect"]["y"]
    tops = []
    rects = []
    for node in walk(tree()):
        if node.get("type") != "con":
            continue
        if node.get("floating") not in (None, "auto_off"):
            continue
        cr = node.get("rect") or {}
        width = cr.get("width", 0)
        height = cr.get("height", 0)
        if width < 400 or height < 200:
            continue
        cx = cr.get("x", 0) + width // 2
        cy = cr.get("y", 0) + height // 2
        if not point_on_monitor(mon, cx, cy):
            continue
        tops.append(cr["y"] - oy)
        rects.append(cr)
    if not tops:
        return None
    content_top = max(tops)
    aligned = [cr for cr in rects if cr["y"] - oy >= content_top - 2]
    if not aligned:
        aligned = rects
    top = oy + content_top
    bottom = min(cr["y"] + cr["height"] for cr in aligned)
    left = min(cr["x"] for cr in aligned)
    right = max(cr["x"] + cr["width"] for cr in aligned)
    return {
        "x": left,
        "y": top,
        "width": right - left,
        "height": bottom - top,
    }


def layout_rect(mon):
    margin = int(os.environ.get("DROPDOWN_MARGIN", "12"))
    work = infer_work_area(mon)
    if work:
        base_x = work["x"] + margin
        base_y = work["y"]
        usable_w = work["width"] - margin * 2
        usable_h = work["height"] - margin
    else:
        rect = mon["rect"]
        w, h = rect["width"], rect["height"]
        if mon.get("transform") in (90, 270):
            w, h = h, w
        reserved = int(os.environ.get("DROPDOWN_RESERVED_TOP", "82"))
        base_x = rect["x"] + margin
        base_y = rect["y"] + reserved + margin
        usable_w = w - margin * 2
        usable_h = h - reserved - margin * 2
    size = os.environ.get("DROPDOWN_SIZE", "100% 100%").split()
    move = os.environ.get("DROPDOWN_MOVE", "0 0").split()
    width = min(pct(size[0], usable_w), usable_w)
    height = min(pct(size[1], usable_h), usable_h)
    x = base_x + pct(move[0], usable_w)
    y = base_y + pct(move[1], usable_h)
    return width, height, x, y


def prepare_sway(node):
    if not node:
        return
    cid = str(node["id"])
    sway(f"[con_id={cid}]", "floating", "enable")
    sway(f"[con_id={cid}]", "fullscreen", "disable")


def place_sway(node, rect):
    if not node:
        return
    cid = str(node["id"])
    w, h, x, y = rect
    sway(f"[con_id={cid}]", "floating", "enable")
    sway(f"[con_id={cid}]", "resize", "set", str(w), str(h))
    sway(f"[con_id={cid}]", "move", "absolute", "position", str(x), str(y))


def hide_sway(node):
    if not node:
        return
    sway(f"[con_id={node['id']}]", "floating", "enable")
    sway(f"[con_id={node['id']}]", "move", "absolute", "position", "10000", "10000")


def hide_sway_mark(name):
    sway(f"[con_mark={name}]", "move", "absolute", "position", "10000", "10000")


def place_x11(wid, rect):
    w, h, x, y = rect
    xdotool("windowmap", str(wid))
    xdotool("windowsize", str(wid), str(w), str(h))
    xdotool("windowmove", str(wid), str(x), str(y))
    xdotool("windowraise", str(wid))


def hide_x11(wid):
    xdotool("windowunmap", str(wid))


def launch_spotify():
    env = os.environ.copy()
    cmd = ["/usr/bin/spotify"]
    if os.path.isfile(preload):
        env["LD_PRELOAD"] = preload
    subprocess.Popen(cmd, env=env, start_new_session=True)


def resolve_spotify(mode, sid):
    node = find_sway(spotify_mark, sid if mode == "sway" else None)
    if node:
        return "sway", node
    managed = sway_x11_wids()
    wids = [w for w in x11_search() if w not in managed]
    if sid and mode == "x11" and sid in wids:
        return "x11", sid
    wid = x11_pick(wids)
    if wid:
        return "x11", wid
    return None, None


def show_panel(mon, spotify_kind, spotify):
    focus_monitor(mon)
    rect = layout_rect(mon)
    if spotify_kind == "sway":
        prepare_sway(spotify)
        place_sway(spotify, rect)
        sway(f"[con_id={spotify['id']}]", "mark", "--add", spotify_mark)
        sway(f"[con_id={spotify['id']}]", "focus")
    else:
        place_x11(spotify, rect)
    sref = spotify["id"] if spotify_kind == "sway" else spotify
    write_state("visible", spotify_kind, sref)


def hide_panel(spotify_kind, spotify):
    if spotify_kind == "sway" and spotify:
        hide_sway(spotify)
    elif spotify_kind == "x11" and spotify:
        hide_x11(spotify)
    else:
        hide_sway_mark(spotify_mark)
    sref = spotify["id"] if spotify_kind == "sway" and spotify else (spotify or 0)
    write_state("hidden", spotify_kind, sref if sref else None)


mon = pick_monitor() or focused_monitor()
state, mode, sid = read_state()
spotify_kind, spotify = resolve_spotify(mode, sid)

if action == "relayout":
    if state != "visible":
        raise SystemExit(0)
    spotify_kind, spotify = resolve_spotify(mode, sid)
    if not spotify:
        raise SystemExit(0)
    show_panel(mon, spotify_kind, spotify)
    raise SystemExit(0)

if state == "visible":
    hide_panel(spotify_kind or mode, spotify)
    raise SystemExit(0)

if not spotify:
    focus_monitor(mon)
    launch_spotify()
    spotify_kind, spotify = None, None
    for _ in range(120):
        time.sleep(0.25)
        spotify_kind, spotify = resolve_spotify("none", None)
        if spotify:
            break
    if not spotify:
        print("dropdown-spotify-sway: spawn failed", file=sys.stderr)
        raise SystemExit(1)

show_panel(mon, spotify_kind, spotify)
PY
