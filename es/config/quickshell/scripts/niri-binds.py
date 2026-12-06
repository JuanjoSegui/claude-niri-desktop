#!/usr/bin/env python3
"""Lee los atajos de ~/.config/niri/config.kdl y los imprime en JSON, agrupados
y descritos en español, para el panel de atajos del widget de Quickshell.

Salida: [{"group": "Ventanas", "items": [{"keys": ["Super+Q"], "desc": "Cerrar ventana"}]}]
Los atajos con la misma acción se juntan (p. ej. Super+← y Super+H).
"""
import json
import os
import re
import sys

CONFIG = os.path.expanduser("~/.config/niri/config.kdl")

# acción -> (grupo, descripción). El orden de los grupos es el de GROUPS.
GROUPS = ["Aplicaciones", "Ventanas", "Foco", "Mover", "Tamaño", "Espacios de trabajo",
          "Monitores", "Capturas", "Multimedia", "Sistema", "Otros"]

ACTIONS = {
    "close-window": ("Ventanas", "Cerrar ventana"),
    "toggle-overview": ("Ventanas", "Vista general"),
    "toggle-window-floating": ("Ventanas", "Alternar ventana flotante"),
    "switch-focus-between-floating-and-tiling": ("Ventanas", "Foco entre flotantes y mosaico"),
    "toggle-column-tabbed-display": ("Ventanas", "Columna en pestañas"),
    "fullscreen-window": ("Ventanas", "Pantalla completa"),
    "consume-or-expel-window-left": ("Ventanas", "Meter/sacar ventana a la izquierda"),
    "consume-or-expel-window-right": ("Ventanas", "Meter/sacar ventana a la derecha"),
    "consume-window-into-column": ("Ventanas", "Meter ventana en la columna"),
    "expel-window-from-column": ("Ventanas", "Sacar ventana de la columna"),
    "center-column": ("Ventanas", "Centrar columna"),
    "center-visible-columns": ("Ventanas", "Centrar columnas visibles"),

    "focus-column-left": ("Foco", "Columna izquierda"),
    "focus-column-right": ("Foco", "Columna derecha"),
    "focus-window-up": ("Foco", "Ventana de arriba"),
    "focus-window-down": ("Foco", "Ventana de abajo"),
    "focus-column-first": ("Foco", "Primera columna"),
    "focus-column-last": ("Foco", "Última columna"),

    "move-column-left": ("Mover", "Columna a la izquierda"),
    "move-column-right": ("Mover", "Columna a la derecha"),
    "move-window-up": ("Mover", "Ventana arriba"),
    "move-window-down": ("Mover", "Ventana abajo"),
    "move-column-to-first": ("Mover", "Columna al principio"),
    "move-column-to-last": ("Mover", "Columna al final"),

    "switch-preset-column-width": ("Tamaño", "Cambiar ancho de columna"),
    "switch-preset-column-width-back": ("Tamaño", "Cambiar ancho (al revés)"),
    "switch-preset-window-height": ("Tamaño", "Cambiar alto de ventana"),
    "reset-window-height": ("Tamaño", "Restablecer alto"),
    "maximize-column": ("Tamaño", "Maximizar columna"),
    "maximize-window-to-edges": ("Tamaño", "Maximizar hasta los bordes"),
    "expand-column-to-available-width": ("Tamaño", "Ocupar el ancho libre"),

    "focus-workspace-up": ("Espacios de trabajo", "Ir al de arriba"),
    "focus-workspace-down": ("Espacios de trabajo", "Ir al de abajo"),
    "move-column-to-workspace-up": ("Espacios de trabajo", "Mover columna al de arriba"),
    "move-column-to-workspace-down": ("Espacios de trabajo", "Mover columna al de abajo"),
    "move-workspace-up": ("Espacios de trabajo", "Subir espacio de trabajo"),
    "move-workspace-down": ("Espacios de trabajo", "Bajar espacio de trabajo"),

    "focus-monitor-left": ("Monitores", "Monitor izquierdo"),
    "focus-monitor-right": ("Monitores", "Monitor derecho"),
    "focus-monitor-up": ("Monitores", "Monitor de arriba"),
    "focus-monitor-down": ("Monitores", "Monitor de abajo"),
    "move-column-to-monitor-left": ("Monitores", "Columna al monitor izquierdo"),
    "move-column-to-monitor-right": ("Monitores", "Columna al monitor derecho"),
    "move-column-to-monitor-up": ("Monitores", "Columna al monitor de arriba"),
    "move-column-to-monitor-down": ("Monitores", "Columna al monitor de abajo"),
    "power-off-monitors": ("Monitores", "Apagar pantallas"),

    "screenshot": ("Capturas", "Captura de zona"),
    "screenshot-screen": ("Capturas", "Captura de pantalla"),
    "screenshot-window": ("Capturas", "Captura de ventana"),

    "show-hotkey-overlay": ("Sistema", "Atajos de niri"),
    "toggle-keyboard-shortcuts-inhibit": ("Sistema", "Pausar atajos de la app"),
    "quit": ("Sistema", "Salir de niri"),
}

# Comandos conocidos de spawn -> (grupo, descripción)
SPAWNS = [
    (r"wpctl set-volume .*SINK.* \S+\+", ("Multimedia", "Subir volumen")),
    (r"wpctl set-volume .*SINK.* \S+-", ("Multimedia", "Bajar volumen")),
    (r"wpctl set-mute .*SINK", ("Multimedia", "Silenciar")),
    (r"wpctl set-mute .*SOURCE", ("Multimedia", "Silenciar micrófono")),
    (r"playerctl play-pause", ("Multimedia", "Reproducir / pausar")),
    (r"playerctl stop", ("Multimedia", "Detener")),
    (r"playerctl previous", ("Multimedia", "Anterior")),
    (r"playerctl next", ("Multimedia", "Siguiente")),
    (r"brightnessctl.*\+", ("Multimedia", "Subir brillo")),
    (r"brightnessctl.*-", ("Multimedia", "Bajar brillo")),
    (r"swaylock", ("Sistema", "Bloquear pantalla")),
    (r"orca", ("Sistema", "Lector de pantalla")),
]

KEY_NAMES = {
    "Mod": "Super", "Super": "Super", "Ctrl": "Ctrl", "Shift": "Shift", "Alt": "Alt",
    "Left": "←", "Right": "→", "Up": "↑", "Down": "↓",
    "Page_Up": "RePág", "Page_Down": "AvPág", "Home": "Inicio", "End": "Fin",
    "Slash": "/", "Comma": ",", "Period": ".", "Minus": "-", "Equal": "=",
    "BracketLeft": "[", "BracketRight": "]", "Escape": "Esc", "Delete": "Supr", "Print": "ImpPant",
    "WheelScrollUp": "Rueda ↑", "WheelScrollDown": "Rueda ↓",
    "WheelScrollLeft": "Rueda ←", "WheelScrollRight": "Rueda →",
    "XF86AudioRaiseVolume": "Vol +", "XF86AudioLowerVolume": "Vol −", "XF86AudioMute": "Silencio",
    "XF86AudioMicMute": "Mic", "XF86AudioPlay": "Play", "XF86AudioStop": "Stop",
    "XF86AudioPrev": "Anterior", "XF86AudioNext": "Siguiente",
    "XF86MonBrightnessUp": "Brillo +", "XF86MonBrightnessDown": "Brillo −",
}


def pretty_key(combo):
    return "+".join(KEY_NAMES.get(p, p) for p in combo.split("+"))


def describe(action, title):
    """Devuelve (grupo, descripción) para el cuerpo de un bind."""
    name = action.split()[0] if action else ""
    arg = action[len(name):].strip().strip('"')

    if name in ("focus-workspace", "move-column-to-workspace"):
        verb = "Ir al" if name == "focus-workspace" else "Mover columna al"
        return "Espacios de trabajo", f"{verb} espacio {arg}"
    if name in ("set-column-width", "set-window-height"):
        what = "Ancho" if name == "set-column-width" else "Alto"
        return "Tamaño", f"{what} {arg}"
    if name in ("spawn", "spawn-sh"):
        cmd = " ".join(re.findall(r'"([^"]*)"', action))
        for pat, res in SPAWNS:
            if re.search(pat, cmd):
                return res
        if title:
            return "Aplicaciones", title
        return "Aplicaciones", "Abrir " + cmd.split()[0].split("/")[-1] if cmd else action
    if name in ACTIONS:
        return ACTIONS[name]
    return "Otros", title or action


def main():
    try:
        text = open(CONFIG, encoding="utf-8").read()
    except OSError as e:
        print(json.dumps([{"group": "Error", "items": [{"keys": [], "desc": str(e)}]}]))
        return

    m = re.search(r"^binds\s*\{(.*?)^\}", text, re.S | re.M)
    body = m.group(1) if m else ""

    entries = {}   # (grupo, desc) -> lista de teclas, en orden de aparición
    for raw in body.splitlines():
        line = raw.split("//", 1)[0].strip() if not raw.strip().startswith("//") else ""
        bm = re.match(r'^(\S+)\s*(.*?)\{\s*(.*?);?\s*\}\s*$', line)
        if not bm:
            continue
        key, attrs, action = bm.groups()
        tm = re.search(r'hotkey-overlay-title="([^"]*)"', attrs)
        title = tm.group(1) if tm else None
        if title and ":" in title:          # "Open a Terminal: alacritty" -> nos quedamos con el programa
            title = "Abrir " + title.split(":", 1)[1].strip()
        group, desc = describe(action.strip(), title)
        entries.setdefault((group, desc), []).append(pretty_key(key))

    # Compactar: "Ir al espacio 1..9" -> una sola línea "Super+1…9"
    for verb in ("Ir al", "Mover columna al"):
        nums = sorted((k for k in entries if k[0] == "Espacios de trabajo" and re.fullmatch(verb + r" espacio \d", k[1])),
                      key=lambda k: k[1])
        if len(nums) > 2:
            first, last = nums[0][1][-1], nums[-1][1][-1]
            sample = entries[nums[0]][0]                       # p. ej. "Super+Ctrl+1"
            merged = sample[: -len(first)] + f"{first}…{last}"
            for k in nums:
                del entries[k]
            entries[("Espacios de trabajo", f"{verb} espacio N")] = [merged]

    # Quitar las variantes con rueda del ratón si hay teclas, y dejar como mucho 2 combinaciones
    for k, keys in entries.items():
        keyboard = [x for x in keys if "Rueda" not in x]
        keys = (keyboard or keys)[:2]
        # Si las dos combinaciones son largas no caben junto a la descripción: dejar la primera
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
