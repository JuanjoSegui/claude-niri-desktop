# niri + Quickshell desktop on Debian 13, written by Claude Code

My desktop on a ThinkPad: Debian 13 with no desktop environment, niri as the compositor and a Quickshell widget. I never edited these files myself: I described what I wanted and Claude Code wrote them.

**Step-by-step guide, from a bare TTY: [STEPS.md](STEPS.md)** · **[Versión en español → es/](es/LEEME.md)**

![Desktop](screenshots/desktop.png)

Video of the whole process (Spanish, YouTube auto-translated subtitles work): https://youtu.be/bSK5nVr0KjQ

## What's inside

| File | Goes to | What it does |
|---|---|---|
| `config/quickshell/shell.qml` | `~/.config/quickshell/` | Wallpaper, horizontal widget (clock, calendar, battery, volume, brightness, Wi-Fi, Bluetooth, Tailscale, notifications, media, power), notification server and popups, keyboard shortcuts panel |
| `config/quickshell/LockScreen.qml` | `~/.config/quickshell/` | Lock screen (ext-session-lock + PAM) |
| `config/quickshell/scripts/niri-binds.py` | `~/.config/quickshell/scripts/` | Reads your niri keybinds for the shortcuts panel |
| `config/niri/config.kdl` | `~/.config/niri/` | niri config (based on the default one) |
| `config/xdg-desktop-portal/niri-portals.conf` | `~/.config/xdg-desktop-portal/` | Portals for screen sharing and file dialogs |
| `local-bin/lock-screen` | `~/.local/bin/` | Called by swayidle before suspend |
| `local-bin/mirror-monitor` | `~/.local/bin/` | Super+P: mirror the laptop on an external monitor (wl-mirror) |
| `niri-setup/*.sh` | anywhere | The three sudo scripts used to go from a bare TTY to niri (packages, install niri, remove GNOME + autologin) |

## Before you use it

- **Wallpaper:** put your image as `~/.config/quickshell/wallpaper.png`. The theme colors (navy and gold) match my RPG wallpaper, which isn't included: change them at the top of `shell.qml`.
- **Quickshell path:** `config.kdl` starts `$HOME/.local/bin/quickshell`. Change it to wherever your binary is (`qs`, `quickshell`…).
- **Font:** the icons use **Material Icons**.
- **Apps the widget calls:** `iw`, `brightnessctl`, `pavucontrol`, `blueman`, `alacritty`, `nmtui` (only if you use NetworkManager), `tailscale` (optional), `swayidle`, `cliphist` + `wl-clipboard`, `wl-mirror`, `fuzzel`, the MATE polkit agent and `python3`.
- **Lock screen PAM:** it uses `/etc/pam.d/swaylock`. That file comes with the swaylock package; if you don't have it, create it with the line `auth include login`.
- **Brightness keys:** on Debian your user can't write the backlight by default. You need a udev rule like the one brightnessctl ships (`/etc/udev/rules.d/90-backlight.rules`), for example:
  `ACTION=="add", SUBSYSTEM=="backlight", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"` and your user in the `video` group.
- **Keyboard and monitors:** `config.kdl` uses the US international layout and monitor names `eDP-1`, `HDMI-A-1` and `HDMI-A-2`. Adjust them (`niri msg outputs`).
- **Claude Desktop** opens at startup and has its own window rule: remove those lines if you don't use it.
- **Setup scripts:** they are what I ran on *my* machine (Debian 13, niri built in `~/niri-setup`). Step 3 **purges GNOME** and enables **autologin on tty1**. Read them before running anything.

## IPC

```
qs ipc call shortcuts toggle       # shortcuts panel
qs ipc call notifications toggle   # notification history (also: dnd, clear)
qs ipc call lock lock              # lock the screen
```
