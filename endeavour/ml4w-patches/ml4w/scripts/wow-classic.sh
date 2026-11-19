#!/usr/bin/env bash
# Launch WoW Classic via Proton-GE (Deck-style local play).
set -euo pipefail

CONFIG="${HOME}/.config/ml4w/wow-classic.env"
GAMEMODE="${HOME}/.config/ml4w/scripts/wow-classic-game-mode.sh"

usage() {
    cat <<'EOF'
Usage: wow-classic.sh [battle.net|wow|install|stop|status|configure|fix-windowed|fix-smooth|setup|logs|desktop] [flags]

  battle.net   Launch Battle.net via Proton-GE (detached; terminal can close)
               Pass --fg to keep the shell attached (debugging).
  wow          Launch WoW Classic exe directly if WOW_EXE is set
  install      Run Battle.net-Setup.exe into the installer prefix
  stop         Kill stuck Battle.net/Wine processes and clear prefix locks
  status       Show install path, running processes, and prefix health
  configure    Disable Battle.net GPU acceleration (fixes CEF crash on Wayland)
  fix-windowed Bordered windowed (floating); match WOW_WINDOW_RESOLUTION
  fix-smooth   Borderless + vsync off (fixes compositor “frame ping-pong” jitter)
  setup        Print one-time setup steps
  logs         Show recent Battle.net / Proton log locations and errors
  desktop      Install ~/.local/share/applications/ml4w-battle-net.desktop

Config: ~/.config/ml4w/wow-classic.env
  BNET_COMPAT_APPID=3588130076   Wine prefix (installer shortcut app id)
  BNET_EXE=...                   Battle.net Launcher.exe inside that prefix
  USE_STEAM_RUNTIME=1            Use Steam Linux Runtime (matches Steam Play)
  PROTON_USE_WINED3D=1             Helps CEF UI on Hyprland/Wayland
  USE_GAMEMODE=1                 Hyprland passthrough before launch
  PROTON_ENABLE_WAYLAND=0        1 = native Wayland (can add present jitter with vsync; try if mouse offset)
  WOW_WINDOW_RESOLUTION=1920x1080  Used by fix-windowed / fix-smooth
  WOW_VIDEO_MODE=borderless        borderless | windowed | fullscreen

Steam Play button: Force Proton-GE, point the shortcut at
  Battle.net Launcher.exe (not Battle.net.exe), and set launch options:

  STEAM_COMPAT_DATA_PATH="$HOME/.local/share/Steam/steamapps/compatdata/3588130076" PROTON_USE_XALIA=0 PROTON_DISABLE_ESYNC=1 PROTON_DISABLE_FSYNC=1 WINE_SIMULATE_WRITECOPY=1 PROTON_USE_WINED3D=1 %command%

  Then run once: wow-classic.sh configure
  Easier: use this script instead.
EOF
}

[[ -f "$CONFIG" ]] && source "$CONFIG"

: "${BNET_COMPAT_APPID:=3588130076}"
: "${BNET_EXE:=$HOME/.local/share/Steam/steamapps/compatdata/$BNET_COMPAT_APPID/pfx/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe}"
: "${WOW_EXE:=}"
: "${PROTON_DIR:=/usr/share/steam/compatibilitytools.d/proton-ge-custom}"
: "${STEAM_RUNTIME:=$HOME/.local/share/Steam/steamapps/common/SteamLinuxRuntime_sniper/_v2-entry-point}"
: "${USE_STEAM_RUNTIME:=1}"
: "${PROTON_DISABLE_ESYNC:=1}"
: "${PROTON_DISABLE_FSYNC:=1}"
: "${PROTON_USE_XALIA:=0}"
: "${PROTON_USE_WINED3D:=1}"
: "${PROTON_LOG:=0}"
: "${WINE_SIMULATE_WRITECOPY:=1}"
: "${WINEDLLOVERRIDES:=locationapi=d}"
: "${BNET_DISABLE_GPU:=1}"
: "${BNET_INSTALLER:=$HOME/Downloads/Battle.net-Setup.exe}"
: "${USE_GAMEMODE:=1}"
: "${USE_GAMESCOPE:=0}"
: "${GAMESCOPE_ARGS:=-W 2560 -H 1440 -f}"
: "${DETACH_LAUNCH:=1}"
: "${BNET_LAUNCH_LOG:=${XDG_STATE_HOME:-$HOME/.local/state}/ml4w/battle.net-launch.log}"
: "${WINE_SHOW_SYSTRAY:=0}"
: "${WINE_TRAY_PROXY:=$HOME/.config/ml4w/scripts/wine-tray-proxy.sh}"
: "${PROTON_ENABLE_WAYLAND:=0}"
: "${WOW_WINDOW_RESOLUTION:=1920x1080}"
: "${WOW_VIDEO_MODE:=borderless}"

bnet_config_path() {
    echo "${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}/pfx/drive_c/users/steamuser/AppData/Roaming/Battle.net/Battle.net.config"
}

ensure_bnet_config() {
    [[ "$BNET_DISABLE_GPU" == "1" ]] || return 0
    local cfg
    cfg=$(bnet_config_path)
    [[ -f "$cfg" ]] || return 0
    python3 - "$cfg" <<'PY'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    data = json.load(f)
client = data.setdefault("Client", {})
if client.get("HardwareAcceleration") == "false":
    sys.exit(0)
client["HardwareAcceleration"] = "false"
with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=4)
    f.write("\n")
print(f"Set Client.HardwareAcceleration=false in {path}")
PY
}

# Wine opens a small "Wine System Tray" XWayland window on tiling compositors.
# HKCU\Software\Wine\Explorer\ShowSystray=0 prevents it (see bnetctl).
ensure_wine_systray_pref() {
    [[ -x "${PROTON_DIR}/proton" ]] || return 0
    [[ -d "$(compat_dir)/pfx" ]] || return 0

    export STEAM_COMPAT_DATA_PATH="$(compat_dir)"
    export STEAM_COMPAT_CLIENT_INSTALL_PATH="/usr/share/steam/compatibilitytools.d"
    export PROTON_DISABLE_ESYNC PROTON_DISABLE_FSYNC PROTON_USE_XALIA
    local show=0
    [[ "${WINE_SHOW_SYSTRAY}" == "1" ]] && show=1

    if [[ "$show" == "1" && -x "$WINE_TRAY_PROXY" ]]; then
        "$WINE_TRAY_PROXY" start || true
    fi

    "${PROTON_DIR}/proton" run reg add 'HKCU\Software\Wine\Explorer' /v ShowSystray /t REG_DWORD /d "$show" /f \
        >/dev/null 2>&1 || true
}

compat_dir() {
    echo "${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}"
}

bnet_dir() {
    echo "${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}/pfx/drive_c/Program Files (x86)/Battle.net"
}

repair_compat_layout() {
    local root="${HOME}/.local/share/Steam/steamapps/compatdata"
    local target
    target=$(compat_dir)
    [[ -d "$target" ]] && return 0
    [[ -d "$root/pfx" ]] || return 0
    echo "Repairing prefix layout: restoring $(basename "$target")"
    mkdir -p "$target"
    for item in config_info pfx pfx.lock tracked_files version; do
        [[ -e "$root/$item" ]] || continue
        mv "$root/$item" "$target/"
    done
}

find_bnet_exe() {
    local dir
    dir=$(bnet_dir)
    if [[ -f "$dir/Battle.net Launcher.exe" ]]; then
        echo "$dir/Battle.net Launcher.exe"
    elif [[ -f "$dir/Battle.net.exe" ]]; then
        echo "$dir/Battle.net.exe"
    fi
}

wow_root() {
    echo "${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}/pfx/drive_c/Program Files (x86)/World of Warcraft"
}

find_wow_exe() {
    local root sub exe
    root=$(wow_root)
    for sub in _forever_ _classic_ _retail_; do
        for exe in Wow.exe WowClassic.exe; do
            if [[ -f "$root/$sub/$exe" ]]; then
                echo "$root/$sub/$exe"
                return 0
            fi
        done
    done
    return 1
}

wow_config_paths() {
    local root sub
    root=$(wow_root)
    for sub in _forever_ _classic_ _retail_; do
        [[ -f "$root/$sub/WTF/Config.wtf" ]] && echo "$root/$sub/WTF/Config.wtf"
    done
}

apply_wow_cvars() {
    local label=$1
    shift
    local paths
    mapfile -t paths < <(wow_config_paths)
    if [[ ${#paths[@]} -eq 0 ]]; then
        echo "No WoW WTF/Config.wtf found under $(wow_root)" >&2
        return 1
    fi
    WOW_CONFIG_PATHS=$(printf '%s\n' "${paths[@]}")
    export WOW_CONFIG_PATHS
    python3 - "$label" "$@" <<'PY'
import os, re, sys
label = sys.argv[1]
rest = sys.argv[2:]
paths = [p for p in os.environ["WOW_CONFIG_PATHS"].splitlines() if p]
keys = dict(zip(rest[::2], rest[1::2]))
for path in paths:
    with open(path, encoding="utf-8") as f:
        lines = f.readlines()
    idx = {k: None for k in keys}
    for i, line in enumerate(lines):
        m = re.match(r"SET\s+(\S+)\s+", line)
        if m and m.group(1) in keys:
            idx[m.group(1)] = i
    for key, val in keys.items():
        line = f'SET {key} "{val}"\n'
        if idx[key] is None:
            lines.append(line)
        else:
            lines[idx[key]] = line
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(lines)
    print(f"Patched {path} ({label})")
PY
}

fix_wow_windowed_config() {
    apply_wow_cvars "bordered windowed ${WOW_WINDOW_RESOLUTION}" \
        gxWindow 1 GxMaximize 0 GxResolution "${WOW_WINDOW_RESOLUTION}" vsync 0
    echo "Restart WoW. Display → Windowed, resolution ${WOW_WINDOW_RESOLUTION}."
}

fix_wow_smooth_config() {
    local mode gx_window gx_max
    mode="${WOW_VIDEO_MODE:-borderless}"
    case "$mode" in
        borderless)
            gx_window=1
            gx_max=1
            ;;
        fullscreen)
            gx_window=0
            gx_max=0
            ;;
        windowed)
            gx_window=1
            gx_max=0
            ;;
        *)
            echo "Unknown WOW_VIDEO_MODE=$mode (borderless|windowed|fullscreen)" >&2
            return 1
            ;;
    esac
    apply_wow_cvars "smooth ${mode} ${WOW_WINDOW_RESOLUTION} vsync=0" \
        gxWindow "$gx_window" GxMaximize "$gx_max" GxResolution "${WOW_WINDOW_RESOLUTION}" vsync 0
    echo "Restart WoW. Mode: ${mode}. If jitter remains, WOW_VIDEO_MODE=fullscreen and rerun fix-smooth."
    echo "Run hyprctl reload; restart Battle.net via wow-classic.sh for Proton env."
}

find_installer() {
    local candidate
    for candidate in \
        "$BNET_INSTALLER" \
        "$HOME/Downloads/Battle.net-Setup.exe" \
        "$HOME/Downloads/Battle.net-Setup(1).exe"; do
        [[ -f "$candidate" ]] || continue
        echo "$candidate"
        return 0
    done
    return 1
}

stop_bnet() {
    local root="${HOME}/.local/share/Steam/steamapps/compatdata"
    local wineserver="${PROTON_DIR}/files/bin/wineserver"
    [[ -x "$wineserver" ]] || wineserver=$(command -v wineserver || true)

    echo "Stopping Battle.net / Wine processes..."
    pkill -f 'Battle.net Launcher.exe' 2>/dev/null || true
    pkill -f 'Battle.net.exe' 2>/dev/null || true
    pkill -f 'Agent\.9450/Agent.exe' 2>/dev/null || true
    pkill -f 'Battle.net-Setup.exe' 2>/dev/null || true
    sleep 2

    if [[ -n "$wineserver" && -x "$wineserver" ]]; then
        STEAM_COMPAT_DATA_PATH="$(compat_dir)" "$wineserver" -k 2>/dev/null || true
        STEAM_COMPAT_DATA_PATH="${root}/3528891620" "$wineserver" -k 2>/dev/null || true
    fi

    rm -f "$(compat_dir)/pfx.lock" "${root}/3528891620/pfx.lock" "${root}/pfx.lock"
    echo "Done. Prefix locks cleared."
}

cmd="${1:-battle.net}"

parse_launch_flags() {
    DETACH_LAUNCH=1
    local -n _out=$1
    shift
    _out=()
    for arg in "$@"; do
        case "$arg" in
            --fg|--foreground) DETACH_LAUNCH=0 ;;
            *) _out+=("$arg") ;;
        esac
    done
}

if [[ "$cmd" == "logs" ]]; then
    prefix="${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}/pfx/drive_c"
    setup_logs="$prefix/ProgramData/Battle.net/Setup/bna_2/Logs"
    client_logs="$prefix/users/steamuser/AppData/Local/Battle.net/Logs"
    echo "Compat app id: $BNET_COMPAT_APPID"
    echo "Battle.net exe: $BNET_EXE"
    echo "Proton prefix:  ${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}/pfx"
    echo
    echo "Setup logs:   $setup_logs"
    echo "Client logs:  $client_logs"
    echo "Steam logs:   $HOME/.local/share/Steam/logs/gameprocess_log.txt"
    echo "Proton debug: PROTON_LOG=1 in wow-classic.env or /tmp/steam-*.log"
    echo
    for dir in "$setup_logs" "$client_logs"; do
        [[ -d "$dir" ]] || continue
        latest=$(ls -t "$dir"/*.log 2>/dev/null | head -1)
        [[ -n "$latest" ]] || continue
        echo "== $(basename "$latest") =="
        rg -i 'error|fail|update|certificate|gpu|crash|exception|timeout' "$latest" 2>/dev/null | tail -15 || tail -15 "$latest"
        echo
    done
    exit 0
fi

if [[ "$cmd" == "stop" ]]; then
    stop_bnet
    exit 0
fi

if [[ "$cmd" == "status" ]]; then
    repair_compat_layout
    echo "Compat app id:  $BNET_COMPAT_APPID"
    echo "Prefix:         $(compat_dir)/pfx"
    exe=$(find_bnet_exe || true)
    if [[ -n "$exe" ]]; then
        echo "Install:        OK ($exe)"
    else
        echo "Install:        MISSING (run: wow-classic.sh install)"
    fi
    echo
    echo "Running processes:"
    pgrep -af 'Battle.net|Agent\.9450/Agent.exe' 2>/dev/null | grep -v pgrep || echo "  none"
    exit 0
fi

if [[ "$cmd" == "fix-windowed" ]]; then
    fix_wow_windowed_config
    exit 0
fi

if [[ "$cmd" == "fix-smooth" ]]; then
    fix_wow_smooth_config
    exit 0
fi

if [[ "$cmd" == "configure" ]]; then
    ensure_bnet_config
    cfg=$(bnet_config_path)
    if [[ -f "$cfg" ]]; then
        rg 'HardwareAcceleration' "$cfg" || true
    else
        echo "No config yet — run the installer first, then configure." >&2
        exit 1
    fi
    exit 0
fi

if [[ "$cmd" == "desktop" ]]; then
    template="$(dirname "${BASH_SOURCE[0]}")/../applications/ml4w-battle-net.desktop"
    desk="${HOME}/.local/share/applications/ml4w-battle-net.desktop"
    mkdir -p "${HOME}/.local/share/applications"
    if [[ -f "$template" ]]; then
        sed "s|@HOME@|$HOME|g" "$template" >"$desk"
    else
        cat >"$desk" <<EOF
[Desktop Entry]
Type=Application
Name=Battle.net
GenericName=Blizzard Launcher
Comment=Battle.net via Proton-GE (wow-classic.sh)
Exec=${HOME}/.config/ml4w/scripts/wow-classic.sh battle.net
Icon=steam_icon_374320
Terminal=false
Categories=Game;
Keywords=blizzard;battle;net;wow;gaming;proton;
StartupNotify=true
EOF
    fi
    update-desktop-database "${HOME}/.local/share/applications" 2>/dev/null || true
    echo "Installed $desk — open Rofi (Alt+D or Alt+Z) and search: Battle.net"
    exit 0
fi

if [[ "$cmd" == "setup" ]]; then
    usage
    cat <<'EOF'

One-time setup:
  1. yay -S proton-ge-custom-bin
  2. Steam → Settings → Compatibility → enable Steam Play for all titles
  3. Add Battle.net-Setup.exe as non-Steam game, force Proton-GE, run installer
  4. Launch: wow-classic.sh battle.net   (or: wow-classic.sh desktop)

Steam is optional — use wow-classic.sh or the .desktop entry unless you want
Battle.net in the Steam library / overlay.

If Steam Play does nothing: the shortcut likely lacks "Force Proton-GE", or
launch options are missing %command%. If it starts then dies quickly, add
STEAM_COMPAT_DATA_PATH pointing at the installer prefix (3588130076).
If it dies after ~30s with GPU errors in logs, run: wow-classic.sh configure
This script bypasses all of the above.
EOF
    exit 0
fi

launch_proton() {
    local exe=$1
    shift || true

    repair_compat_layout

    if [[ ! -f "$exe" ]]; then
        echo "Missing: $exe" >&2
        if installer=$(find_installer || true); then
            echo "Battle.net is not installed. Run: wow-classic.sh install" >&2
            echo "Installer found at: $installer" >&2
        else
            echo "Download Battle.net-Setup.exe, then run: wow-classic.sh install" >&2
        fi
        exit 1
    fi
    if [[ ! -x "${PROTON_DIR}/proton" ]]; then
        echo "Proton not found: ${PROTON_DIR}/proton" >&2
        exit 1
    fi

    ensure_bnet_config
    ensure_wine_systray_pref

    export STEAM_COMPAT_DATA_PATH="${HOME}/.local/share/Steam/steamapps/compatdata/${BNET_COMPAT_APPID}"
    export STEAM_COMPAT_CLIENT_INSTALL_PATH="/usr/share/steam/compatibilitytools.d"
    export PROTON_DISABLE_ESYNC PROTON_DISABLE_FSYNC PROTON_USE_XALIA PROTON_USE_WINED3D PROTON_LOG
    export WINE_SIMULATE_WRITECOPY WINEDLLOVERRIDES
    if [[ "$PROTON_ENABLE_WAYLAND" == "1" ]]; then
        export PROTON_ENABLE_WAYLAND=1
    else
        unset PROTON_ENABLE_WAYLAND
    fi

    local proton=( "${PROTON_DIR}/proton" run "$exe" "$@" )
    if [[ "$USE_STEAM_RUNTIME" == "1" && -x "$STEAM_RUNTIME" ]]; then
        proton=( "$STEAM_RUNTIME" --verb=waitforexitandrun -- "${PROTON_DIR}/proton" waitforexitandrun "$exe" "$@" )
    fi

    if [[ "$USE_GAMESCOPE" == "1" ]] && command -v gamescope >/dev/null 2>&1; then
        if [[ "${DETACH_LAUNCH}" == "1" ]]; then
            # shellcheck disable=SC2086
            setsid gamescope $GAMESCOPE_ARGS -- "${proton[@]}" \
                >>"$BNET_LAUNCH_LOG" 2>&1 < /dev/null &
            disown
            echo "Started in background (log: $BNET_LAUNCH_LOG)"
            return 0
        fi
        # shellcheck disable=SC2086
        exec gamescope $GAMESCOPE_ARGS -- "${proton[@]}"
    fi

    if [[ "${DETACH_LAUNCH}" == "1" ]]; then
        mkdir -p "$(dirname "$BNET_LAUNCH_LOG")"
        setsid "${proton[@]}" >>"$BNET_LAUNCH_LOG" 2>&1 < /dev/null &
        disown
        echo "Started in background (log: $BNET_LAUNCH_LOG)"
        return 0
    fi

    exec "${proton[@]}"
}

[[ "$USE_GAMEMODE" == "1" && -x "$GAMEMODE" ]] && "$GAMEMODE" || true

case "$cmd" in
    battle.net|bnet)
        stop_bnet
        parse_launch_flags extra "${@:2}"
        exe=$(find_bnet_exe || true)
        [[ -n "$exe" ]] || exe="$BNET_EXE"
        launch_proton "$exe" "${extra[@]}"
        ;;
    install|installer)
        DETACH_LAUNCH=0
        stop_bnet
        installer=$(find_installer) || {
            echo "Battle.net-Setup.exe not found in ~/Downloads" >&2
            exit 1
        }
        echo "Running installer: $installer"
        launch_proton "$installer"
        ;;
    wow)
        if [[ -z "$WOW_EXE" ]]; then
            WOW_EXE=$(find_wow_exe) || {
                echo "Set WOW_EXE in $CONFIG or install WoW under $(wow_root)" >&2
                exit 1
            }
        fi
        parse_launch_flags extra "${@:2}"
        launch_proton "$WOW_EXE" "${extra[@]}"
        ;;
    -h|--help|help)
        usage
        ;;
    *)
        echo "Unknown command: $cmd" >&2
        usage >&2
        exit 1
        ;;
esac
