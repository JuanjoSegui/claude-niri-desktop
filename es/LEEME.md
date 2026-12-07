# Escritorio niri + Quickshell en Debian 13, escrito por Claude Code

El escritorio de mi ThinkPad: Debian 13 sin entorno de escritorio, niri como compositor y un widget de Quickshell. No he editado ni un archivo a mano: describí lo que quería y Claude Code los escribió.

**Guía paso a paso, desde la consola: [PASOS.md](PASOS.md)**

![Escritorio](../screenshots/desktop.png)

Vídeo con todo el proceso: https://youtu.be/bSK5nVr0KjQ

## Qué hay

| Archivo | Va en | Qué hace |
|---|---|---|
| `config/quickshell/shell.qml` | `~/.config/quickshell/` | Fondo, widget horizontal (hora, calendario, batería, volumen, brillo, wifi, Bluetooth, Tailscale, notificaciones, multimedia, energía), servidor de notificaciones y avisos, panel de atajos |
| `config/quickshell/Bloqueo.qml` | `~/.config/quickshell/` | Pantalla de bloqueo (ext-session-lock + PAM) |
| `config/quickshell/scripts/niri-binds.py` | `~/.config/quickshell/scripts/` | Lee tus atajos de niri para el panel de atajos |
| `config/niri/config.kdl` | `~/.config/niri/` | Configuración de niri (parte de la que trae por defecto) |
| `config/xdg-desktop-portal/niri-portals.conf` | `~/.config/xdg-desktop-portal/` | Portales para compartir pantalla y los diálogos de archivos |
| `local-bin/bloquear-pantalla` | `~/.local/bin/` | Lo llama swayidle antes de suspender |
| `local-bin/espejo-monitor` | `~/.local/bin/` | Super+P: espejo del portátil en un monitor externo (wl-mirror) |
| `niri-setup/*.sh` | donde quieras | Los tres scripts con sudo para pasar de la consola a niri (paquetes, instalar niri, quitar GNOME + autologin) |

## Antes de usarlo

- **Fondo:** pon tu imagen como `~/.config/quickshell/wallpaper.png`. Los colores (azul marino y dorado) van a juego con mi fondo RPG, que no está incluido: se cambian al principio de `shell.qml`.
- **Ruta de Quickshell:** `config.kdl` arranca `$HOME/.local/bin/quickshell`. Cámbiala por donde tengas el binario (`qs`, `quickshell`…).
- **Fuente:** los iconos usan **Material Icons**.
- **Programas que usa el widget:** `iw`, `brightnessctl`, `pavucontrol`, `blueman`, `alacritty`, `nmtui` (solo si usas NetworkManager), `tailscale` (opcional), `swayidle`, `cliphist` + `wl-clipboard`, `wl-mirror`, `fuzzel`, el agente de polkit de MATE y `python3`.
- **PAM de la pantalla de bloqueo:** usa `/etc/pam.d/swaylock`. Ese archivo lo instala el paquete swaylock; si no lo tienes, créalo con la línea `auth include login`.
- **Teclas de brillo:** en Debian tu usuario no puede cambiar el brillo por defecto. Hace falta una regla de udev como la que trae brightnessctl (`/etc/udev/rules.d/90-backlight.rules`), por ejemplo:
  `ACTION=="add", SUBSYSTEM=="backlight", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"` y tu usuario en el grupo `video`.
- **Teclado y monitores:** `config.kdl` usa el teclado EE. UU. internacional y los monitores `eDP-1`, `HDMI-A-1` y `HDMI-A-2`. Ajústalos (`niri msg outputs`).
- **Claude Desktop** se abre al iniciar y tiene su propia regla de ventana: quita esas líneas si no lo usas.
- **Scripts de instalación:** son los que ejecuté en *mi* equipo (Debian 13, niri compilado en `~/niri-setup`). El paso 3 **desinstala GNOME** y activa el **inicio de sesión automático en tty1**. Léelos antes de ejecutar nada.

## IPC

```
qs ipc call atajos toggle           # panel de atajos
qs ipc call notificaciones toggle   # historial de notificaciones (también: dnd, clear)
qs ipc call bloqueo lock            # bloquear la pantalla
```
