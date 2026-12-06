#!/usr/bin/env python3
"""Reads the keybinds from ~/.config/niri/config.kdl and prints them as JSON, grouped
and described, for the keyboard shortcuts panel of the Quickshell widget.

Output: [{"group": "Windows", "items": [{"keys": ["Super+Q"], "desc": "Close window"}]}]
Binds with the same action are merged (e.g. Super+← and Super+H).
"""
import json
import os
import re
import sys

CONFIG = os.path.expanduser("~/.config/niri/config.kdl")

# action -> (group, description). Groups are shown in the GROUPS order.
GROUPS = ["Apps", "Windows", "Focus", "Move", "Size", "Workspaces",
          "Monitors", "Screenshots", "Media", "System", "Other"]

ACTIONS = {
    "close-window": ("Windows", "Close window"),
    "toggle-overview": ("Windows", "Overview"),
    "toggle-window-floating": ("Windows", "Toggle floating"),
    "switch-focus-between-floating-and-tiling": ("Windows", "Focus floating / tiling"),
    "toggle-column-tabbed-display": ("Windows", "Tabbed column"),
    "fullscreen-window": ("Windows", "Fullscreen"),
    "consume-or-expel-window-left": ("Windows", "Consume/expel left"),
    "consume-or-expel-window-right": ("Windows", "Consume/expel right"),
    "consume-window-into-column": ("Windows", "Consume into column"),
    "expel-window-from-column": ("Windows", "Expel from column"),
    "center-column": ("Windows", "Center column"),
    "center-visible-columns": ("Windows", "Center visible columns"),

    "focus-column-left": ("Focus", "Column left"),
    "focus-column-right": ("Focus", "Column right"),
    "focus-window-up": ("Focus", "Window up"),
    "focus-window-down": ("Focus", "Window down"),
    "focus-column-first": ("Focus", "First column"),
    "focus-column-last": ("Focus", "Last column"),

    "move-column-left": ("Move", "Column left"),
    "move-column-right": ("Move", "Column right"),
    "move-window-up": ("Move", "Window up"),
    "move-window-down": ("Move", "Window down"),
    "move-column-to-first": ("Move", "Column to first"),
    "move-column-to-last": ("Move", "Column to last"),

    "switch-preset-column-width": ("Size", "Cycle column width"),
    "switch-preset-column-width-back": ("Size", "Cycle width (back)"),
    "switch-preset-window-height": ("Size", "Cycle window height"),
    "reset-window-height": ("Size", "Reset height"),
    "maximize-column": ("Size", "Maximize column"),
    "maximize-window-to-edges": ("Size", "Maximize to edges"),
    "expand-column-to-available-width": ("Size", "Expand to free width"),

    "focus-workspace-up": ("Workspaces", "Go up"),
    "focus-workspace-down": ("Workspaces", "Go down"),
    "move-column-to-workspace-up": ("Workspaces", "Move column up"),
    "move-column-to-workspace-down": ("Workspaces", "Move column down"),
    "move-workspace-up": ("Workspaces", "Move workspace up"),
    "move-workspace-down": ("Workspaces", "Move workspace down"),

    "focus-monitor-left": ("Monitors", "Monitor left"),
    "focus-monitor-right": ("Monitors", "Monitor right"),
    "focus-monitor-up": ("Monitors", "Monitor up"),
    "focus-monitor-down": ("Monitors", "Monitor down"),
    "move-column-to-monitor-left": ("Monitors", "Column to left monitor"),
    "move-column-to-monitor-right": ("Monitors", "Column to right monitor"),
    "move-column-to-monitor-up": ("Monitors", "Column to upper monitor"),
    "move-column-to-monitor-down": ("Monitors", "Column to lower monitor"),
    "power-off-monitors": ("Monitors", "Turn off screens"),

    "screenshot": ("Screenshots", "Area"),
    "screenshot-screen": ("Screenshots", "Screen"),
    "screenshot-window": ("Screenshots", "Window"),

    "show-hotkey-overlay": ("System", "niri hotkeys"),
    "toggle-keyboard-shortcuts-inhibit": ("System", "Inhibit app shortcuts"),
    "quit": ("System", "Quit niri"),
}

# Known spawn commands -> (group, description)
SPAWNS = [
    (r"wpctl set-volume .*SINK.* \S+\+", ("Media", "Volume up")),
    (r"wpctl set-volume .*SINK.* \S+-", ("Media", "Volume down")),
    (r"wpctl set-mute .*SINK", ("Media", "Mute")),
    (r"wpctl set-mute .*SOURCE", ("Media", "Mute mic")),
    (r"playerctl play-pause", ("Media", "Play / pause")),
    (r"playerctl stop", ("Media", "Stop")),
    (r"playerctl previous", ("Media", "Previous")),
    (r"playerctl next", ("Media", "Next")),
    (r"brightnessctl.*\+", ("Media", "Brightness up")),
    (r"brightnessctl.*-", ("Media", "Brightness down")),
    (r"swaylock", ("System", "Lock screen")),
    (r"orca", ("System", "Screen reader")),
]

KEY_NAMES = {
    "Mod": "Super", "Super": "Super", "Ctrl": "Ctrl", "Shift": "Shift", "Alt": "Alt",
    "Left": "←", "Right": "→", "Up": "↑", "Down": "↓",
    "Page_Up": "PgUp", "Page_Down": "PgDn", "Home": "Home", "End": "End",
    "Slash": "/", "Comma": ",", "Period": ".", "Minus": "-", "Equal": "=",
    "BracketLeft": "[", "BracketRight": "]", "Escape": "Esc", "Delete": "Del", "Print": "Print",
    "WheelScrollUp": "Wheel ↑", "WheelScrollDown": "Wheel ↓",
    "WheelScrollLeft": "Wheel ←", "WheelScrollRight": "Wheel →",
    "XF86AudioRaiseVolume": "Vol +", "XF86AudioLowerVolume": "Vol −", "XF86AudioMute": "Mute",
    "XF86AudioMicMute": "Mic", "XF86AudioPlay": "Play", "XF86AudioStop": "Stop",
    "XF86AudioPrev": "Prev", "XF86AudioNext": "Next",
    "XF86MonBrightnessUp": "Bright +", "XF86MonBrightnessDown": "Bright −",
}


def pretty_key(combo):
    return "+".join(KEY_NAMES.get(p, p) for p in combo.split("+"))


def describe(action, title):
    """Returns (group, description) for the body of a bind."""
    name = action.split()[0] if action else ""
    arg = action[len(name):].strip().strip('"')

    if name in ("focus-workspace", "move-column-to-workspace"):
        verb = "Go to" if name == "focus-workspace" else "Move column to"
        return "Workspaces", f"{verb} workspace {arg}"
    if name in ("set-column-width", "set-window-height"):
        what = "Width" if name == "set-column-width" else "Height"
        return "Size", f"{what} {arg}"
    if name in ("spawn", "spawn-sh"):
        cmd = " ".join(re.findall(r'"([^"]*)"', action))
        for pat, res in SPAWNS:
            if re.search(pat, cmd):
                return res
        if title:
            return "Apps", title
        return "Apps", "Open " + cmd.split()[0].split("/")[-1] if cmd else action
    if name in ACTIONS:
        return ACTIONS[name]
    return "Other", title or action


def main():
    try:
        text = open(CONFIG, encoding="utf-8").read()
    except OSError as e:
        print(json.dumps([{"group": "Error", "items": [{"keys": [], "desc": str(e)}]}]))
        return

    m = re.search(r"^binds\s*\{(.*?)^\}", text, re.S | re.M)
    body = m.group(1) if m else ""

    entries = {}   # (group, desc) -> list of keys, in order of appearance
    for raw in body.splitlines():
        line = raw.split("//", 1)[0].strip() if not raw.strip().startswith("//") else ""
        bm = re.match(r'^(\S+)\s*(.*?)\{\s*(.*?);?\s*\}\s*$', line)
        if not bm:
            continue
        key, attrs, action = bm.groups()
        tm = re.search(r'hotkey-overlay-title="([^"]*)"', attrs)
        title = tm.group(1) if tm else None
        if title and ":" in title:          # "Open a Terminal: alacritty" -> keep the program
            title = "Open " + title.split(":", 1)[1].strip()
        group, desc = describe(action.strip(), title)
        entries.setdefault((group, desc), []).append(pretty_key(key))

    # Compact: "Go to workspace 1..9" -> a single line "Super+1…9"
    for verb in ("Go to", "Move column to"):
        nums = sorted((k for k in entries if k[0] == "Workspaces" and re.fullmatch(verb + r" workspace \d", k[1])),
                      key=lambda k: k[1])
        if len(nums) > 2:
            first, last = nums[0][1][-1], nums[-1][1][-1]
            sample = entries[nums[0]][0]                       # e.g. "Super+Ctrl+1"
            merged = sample[: -len(first)] + f"{first}…{last}"
            for k in nums:
                del entries[k]
            entries[("Workspaces", f"{verb} workspace N")] = [merged]

    # Drop the mouse-wheel variants if there are keys, and keep at most 2 combos
    for k, keys in entries.items():
        keyboard = [x for x in keys if "Wheel" not in x]
        keys = (keyboard or keys)[:2]
        # If both combos are long they don't fit next to the description: keep the first
        if len(keys) == 2 and len(keys[0]) + len(keys[1]) > 22:
            keys = keys[:1]
        entries[k] = keys

    out = []
    for g in GROUPS:
        items = [{"keys": keys, "desc": desc} for (grp, desc), keys in entries.items() if grp == g]
        if items:
            out.append({"group": g, "items": items})
    json.dump(out, sys.stdout, ensure_ascii=False)


if __name__ == "__main__":
    main()
