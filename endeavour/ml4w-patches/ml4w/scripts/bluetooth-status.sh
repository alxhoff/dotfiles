#!/usr/bin/env python3
# Waybar custom/bluetooth: adapter power + connected device summary.
from __future__ import annotations

import json
import re
import subprocess


ICON = "\uf293"  # Font Awesome bluetooth
TIMEOUT = 2


def run(*args: str) -> str:
    try:
        return subprocess.check_output(
            args,
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=TIMEOUT,
        ).strip()
    except (subprocess.CalledProcessError, FileNotFoundError, subprocess.TimeoutExpired):
        return ""


def service_active() -> bool:
    out = run("systemctl", "is-active", "bluetooth")
    return out == "active"


def parse_show(out: str) -> tuple[bool, str]:
    powered = False
    name = "Bluetooth"
    for line in out.splitlines():
        if "Powered:" in line:
            powered = line.split(":", 1)[1].strip().lower() == "yes"
        elif line.strip().startswith("Name:"):
            name = line.split(":", 1)[1].strip() or name
    return powered, name


def connected_devices() -> list[tuple[str, str]]:
    # Prefer "devices Connected" (bluez 5.65+); fall back to paired + info.
    out = run("bluetoothctl", "devices", "Connected")
    devices: list[tuple[str, str]] = []
    if out:
        for line in out.splitlines():
            m = re.match(r"Device\s+([0-9A-Fa-f:]{17})\s+(.+)$", line.strip())
            if m:
                devices.append((m.group(1), m.group(2)))
        return devices

    for line in run("bluetoothctl", "devices").splitlines():
        m = re.match(r"Device\s+([0-9A-Fa-f:]{17})\s+(.+)$", line.strip())
        if not m:
            continue
        addr, alias = m.group(1), m.group(2)
        info = run("bluetoothctl", "info", addr)
        if re.search(r"Connected:\s*yes", info, re.I):
            devices.append((addr, alias))
    return devices


def short_name(name: str, limit: int = 14) -> str:
    if len(name) <= limit:
        return name
    return name[: limit - 1] + "…"


def build() -> dict:
    if not service_active():
        return {
            "text": f"{ICON} off",
            "tooltip": "Bluetooth service inactive\nLeft-click to open manager / start service",
            "class": "disabled",
        }

    show = run("bluetoothctl", "show")
    if not show:
        return {
            "text": f"{ICON} —",
            "tooltip": "No Bluetooth adapter found",
            "class": "disabled",
        }

    powered, ctrl = parse_show(show)
    if not powered:
        return {
            "text": f"{ICON} off",
            "tooltip": f"{ctrl}\nPowered: no",
            "class": "off",
        }

    devices = connected_devices()
    if not devices:
        return {
            "text": f"{ICON}",
            "tooltip": f"{ctrl}\nPowered: yes\nNo connected devices",
            "class": "on",
        }

    labels = [short_name(alias) for _, alias in devices]
    tooltip_lines = [ctrl, "Powered: yes", "", "Connected:"]
    for addr, alias in devices:
        tooltip_lines.append(f"  {alias} ({addr})")

    text = f"{ICON} {labels[0]}" if len(labels) == 1 else f"{ICON} {len(devices)}"
    if len(labels) == 1 and len(devices) == 1:
        pass
    elif len(labels) > 1:
        text = f"{ICON} {labels[0]}+{len(devices) - 1}"

    return {
        "text": text,
        "tooltip": "\n".join(tooltip_lines),
        "class": "connected",
    }


def main() -> int:
    print(json.dumps(build(), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
