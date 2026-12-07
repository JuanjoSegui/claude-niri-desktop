# Steps: from an empty Debian to a custom desktop with niri, Claude Desktop and a Quickshell widget

> Versión en español: [es/PASOS.md](es/PASOS.md)

This is the detailed guide to what was done in the video «La personalización extrema ha llegado a tu PC» (extreme customization has reached your PC). It starts from **Debian 13 with no desktop** and ends with a desktop running niri, Claude Desktop opening at boot, a Quickshell widget (clock, calendar, battery, volume, brightness, Wi-Fi, Bluetooth and notifications), a custom lock screen and a keyboard-shortcuts panel.

![Final result](screenshots/desktop.png)

| Lock screen | Shortcuts panel |
|---|---|
| ![Lock screen](screenshots/lock-screen.png) | ![Shortcuts panel](screenshots/shortcuts.png) |

In the video **Claude** did all of this from plain-language requests; I only typed the `sudo` passwords. Here are the real commands, so you can do it by hand or ask Claude step by step. At the end you'll find the list of **mistakes you shouldn't make**: we made every one of them.

The files in this repository's root are the English version (texts and comments translated); the Spanish originals are in [`es/`](es/). The screenshots show the Spanish texts.

## Before you start

- **Tested on:** a ThinkPad with Intel UHD 620, Debian 13 "trixie", niri v26.04, Quickshell v0.3.2, Claude Desktop 6.28899.6 (November 2026). Other versions may change a step or two.
- **You need:** `sudo` rights, an internet connection and about 10 GB free (building niri and Quickshell takes room).
- **Time:** about 2–3 hours the first time; the builds are the slow part.
- **Displays and keyboard:** [`config/niri/config.kdl`](config/niri/config.kdl) uses my display names (`eDP-1`, `HDMI-A-1`, `HDMI-A-2`) and the US international layout. Replace them with yours. `niri msg outputs` lists your displays.
- **The scripts in [`niri-setup/`](niri-setup/) are the original ones from the video and contain two bugs** (see mistakes 1 and 2). Use the fixed commands in this guide, not those scripts as they are.

---

## Step 0 · Install Debian 13 without a desktop

1. Download the Debian 13 **netinst** image from [debian.org](https://www.debian.org/distrib/netinst) and install it.
2. On the **software selection (tasksel)** screen, untick everything except **"standard system utilities"**. No GNOME, KDE or any other environment.
3. Get online. If you can, install **NetworkManager** for Wi-Fi right away (in the video Wi-Fi was left configured with ifupdown and had to be migrated later, see mistake 9):
   ```bash
   sudo apt install network-manager
   sudo nmtui
   ```
4. Install **Claude Code** (the terminal version) following the [official install guide](https://code.claude.com/docs). Start it with `claude` and log in.

If you do it as in the video, the first message to Claude was:

> I want a desktop with niri that boots into you. Install niri, add the official Claude Desktop repository, install it and make niri open it at startup.

## Step 1 · Stop apt from installing "recommends" (do this first)

This keeps a package from pulling in a whole desktop you didn't ask for (mistake 1):

```bash
echo 'APT::Install-Recommends "false";' | sudo tee /etc/apt/apt.conf.d/99no-recommends
```

## Step 2 · Base packages and Claude Desktop

Build dependencies for niri, the terminal (alacritty), the launcher (fuzzel) and the minimum Claude Desktop needs. **Note there's no `xdg-desktop-portal-gnome`, waybar or mako here.**

```bash
sudo apt-get update
sudo apt-get install -y curl gnupg git ca-certificates build-essential pkg-config clang \
  libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev libwayland-dev libinput-dev \
  libdbus-1-dev libsystemd-dev libseat-dev libpipewire-0.3-dev libpango1.0-dev libdisplay-info-dev \
  libxcb1-dev libxcb-cursor-dev libxcb-composite0-dev libxcb-res0-dev \
  xwayland alacritty fuzzel gnome-keyring xdg-desktop-portal-gtk \
  mesa-vulkan-drivers libgl1-mesa-dri fonts-noto-core seatd
```

Official Claude Desktop repository ([docs](https://code.claude.com/docs/en/desktop-linux)). The script **checks the key fingerprint** before adding the repository:

```bash
sudo bash -c '
set -e
KEY=/usr/share/keyrings/claude-desktop-archive-keyring.asc
curl -fsSLo "$KEY" https://downloads.claude.ai/claude-desktop/key.asc
FPR=$(gpg --show-keys --with-colons "$KEY" | awk -F: "/^fpr/{print \$10; exit}")
[ "$FPR" = "31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE" ] || { echo "Unexpected fingerprint: $FPR"; rm -f "$KEY"; exit 1; }
echo "deb [arch=amd64,arm64 signed-by=$KEY] https://downloads.claude.ai/claude-desktop/apt/stable stable main" > /etc/apt/sources.list.d/claude-desktop.list
apt-get update && apt-get install -y claude-desktop
'
sudo usermod -aG kvm,video,input "$USER"
```

Compare the fingerprint with the one in the official docs before trusting it. `gnome-keyring` isn't a desktop: it's where Claude Desktop stores your session so you don't have to log in every time.

## Step 3 · Build niri and xwayland-satellite

niri isn't in the Debian 13 repositories, so it's built from source. First, Rust:

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
```

Fetch the latest release of each and build them (about 6 minutes on an 8-thread laptop):

```bash
mkdir -p ~/niri-setup && cd ~/niri-setup
for r in YaLTeR/niri Supreeeme/xwayland-satellite; do
  n=${r#*/}
  tag=$(git ls-remote --tags --refs https://github.com/$r | awk -F/ '{print $3}' | grep -E '^v[0-9]' | sort -V | tail -1)
  echo "$n $tag"
  [ -d $n ] || git clone -q --depth 1 -b $tag https://github.com/$r $n
done
(cd niri && ~/.cargo/bin/cargo build --release)
(cd xwayland-satellite && ~/.cargo/bin/cargo build --release)
```

Install them system-wide with [`niri-setup/2-install-niri.sh`](niri-setup/2-install-niri.sh), which has no bugs:

```bash
sudo bash ~/niri-setup/2-install-niri.sh
```

(Copy that script to `~/niri-setup/` first.) xwayland-satellite lets old X11 apps run inside niri.

## Step 4 · Boot straight in: autologin on tty1 → niri → Claude Desktop

Automatic login on the first console:

```bash
sudo install -d /etc/systemd/system/getty@tty1.service.d
sudo tee /etc/systemd/system/getty@tty1.service.d/autologin.conf >/dev/null <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $USER --noclear %I \$TERM
EOF
sudo systemctl set-default multi-user.target
sudo systemctl daemon-reload
```

Then start niri when you land on tty1. Add this to the end of `~/.bash_profile`. **The `[[ $- == *i* ]]` part is essential**; without it the laptop gets stuck on a black screen (mistake 2):

```bash
[ -f ~/.bashrc ] && . ~/.bashrc
# Start niri -> Claude Desktop when logging in on tty1
# (interactive shells only: niri-session starts a login shell, which would otherwise loop)
if [[ $- == *i* ]] && [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
    exec niri-session
fi
```

## Step 5 · niri's configuration

Copy [`config/niri/config.kdl`](config/niri/config.kdl) to `~/.config/niri/config.kdl` and adjust the displays and keyboard. It starts Quickshell from `~/.local/bin/quickshell`, where step 8 installs it. What matters in it:

- **US international keyboard** (`layout "us"`, `variant "intl"`), with dead keys for accents. If you don't need them, use your own layout.
- **Claude Desktop at startup**, maximized, and reopened automatically if you close it.
- **Transparent layout background** (`background-color "transparent"` inside `layout`), so Quickshell's wallpaper shows (mistake 10).
- **Displays kept apart** (laptop at `x=0`, external monitor at `x=20000`), for mirroring (mistake 12).
- What starts with niri: polkit agent, Quickshell, swayidle and the clipboard history.

Check it before rebooting:

```bash
niri validate
```

niri reloads its config on save: no restart needed to see changes. Now reboot once to test the automatic start:

```bash
sudo reboot
```

If it stays black: `Ctrl+Alt+F2`, log in there and check step 4.

## Step 6 · Make every shortcut work

niri's example config calls programs that aren't installed:

```bash
sudo apt install -y swaylock playerctl brightnessctl
```

(`orca` is the screen reader: install it if you use it.) The **brightness** keys will say "Permission denied" until you add this udev rule:

```bash
echo 'ACTION=="add", SUBSYSTEM=="backlight", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"' | sudo tee /etc/udev/rules.d/90-backlight.rules
sudo udevadm trigger --subsystem-match=backlight --action=add
```

Main shortcuts: **Super+T** terminal · **Super+D** launcher · **Super+Alt+L** lock · **Super+Shift+C** clipboard history · **Super+P** mirror to the external monitor · **Super+O** overview · **Super+Shift+E** quit.

## Step 7 · Polkit agent (password prompt)

niri ships nothing to show the "enter your password" window when an app asks for privileges. Without it, installers such as ArtCraft Launcher fail with error 127 (mistake 5):

```bash
sudo apt install mate-polkit
```

`config.kdl` already has `spawn-at-startup "/usr/libexec/polkit-mate-authentication-agent-1"`. It's about 68 KB and doesn't install the MATE desktop.

## Step 8 · Quickshell (the widget)

Quickshell isn't in Debian 13: it's built from source. Dependencies:

```bash
sudo apt install cmake ninja-build qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev \
  qt6-wayland-dev qt6-wayland-private-dev qt6-shadertools-dev qt6-svg-dev spirv-tools wayland-protocols libwayland-dev \
  libcli11-dev libjemalloc-dev libpipewire-0.3-dev libdrm-dev libgbm-dev libvulkan-dev libpam0g-dev \
  libpolkit-agent-1-dev libpolkit-gobject-1-dev libglib2.0-dev libxcb1-dev \
  qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-window \
  qml6-module-qtquick-templates qml6-module-qtqml-workerscript upower iw fonts-material-design-icons-iconfont \
  qt6-wayland
```

**`qt6-wayland` is essential**: without it Quickshell starts as if it were on X11 and can't place itself on the desktop (mistake 8).

Debian 13's Wayland protocols are too old for Quickshell 0.3.2, so a local copy of version 1.50 is used without touching the system (mistake 7):

```bash
mkdir -p ~/.local/src/pc && cd ~/.local/src
git clone -q --depth 1 --branch 1.50 https://gitlab.freedesktop.org/wayland/wayland-protocols.git
cat > ~/.local/src/pc/wayland-protocols.pc <<EOF
prefix=/usr
datarootdir=\${prefix}/share
pkgdatadir=$HOME/.local/src/wayland-protocols

Name: Wayland Protocols
Description: Wayland protocol files (1.50, local copy for building quickshell)
Version: 1.50
EOF
```

Build and install into `~/.local` (no `sudo`):

```bash
cd ~/.local/src
git clone -q --depth 1 --branch v0.3.2 https://github.com/quickshell-mirror/quickshell.git
cd quickshell
PKG_CONFIG_PATH=$HOME/.local/src/pc cmake -GNinja -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_INSTALL_PREFIX="$HOME/.local" -DCRASH_HANDLER=OFF -DDISTRIBUTOR="local build (Debian 13)"
cmake --build build -j6
cmake --install build
~/.local/bin/quickshell --version
```

Copy the widget and its lock screen:

```bash
mkdir -p ~/.config/quickshell/scripts
cp config/quickshell/shell.qml config/quickshell/LockScreen.qml ~/.config/quickshell/
cp config/quickshell/scripts/niri-binds.py ~/.config/quickshell/scripts/
```

Save your wallpaper as `~/.config/quickshell/wallpaper.png` (the RPG one from the video isn't included). The colours are at the top of `shell.qml`. Quickshell applies changes on save.

What the widget does: clock and date, a **⌨ Shortcuts** button that reads your `config.kdl` and lists the shortcuts by group, lock / suspend / reboot / power-off buttons (reboot and power-off need a second click), a Monday-to-Sunday calendar, battery, volume (click: mixer), brightness, Wi-Fi icon (click: nmtui) and Bluetooth icon (click: Blueman; right click: on/off), and a notification bell with history and do-not-disturb.

**Lock screen:** `LockScreen.qml` replaces swaylock, with a password field that's always visible. It checks the password through PAM using `/etc/pam.d/swaylock`, which comes with the swaylock package: keep it installed. Lock with the 🔒 button, with `qs ipc call lock lock`, or by closing the lid (step 10).

## Step 9 · Wi-Fi and Bluetooth with NetworkManager and Blueman

The widget's icons open `nmtui` and Blueman:

```bash
sudo apt install network-manager blueman
```

**If the Debian installer set up your Wi-Fi with ifupdown** (check whether it appears in `/etc/network/interfaces`), NetworkManager will see it as *unmanaged* and won't touch it. Moving it to NetworkManager **drops the connection for a moment**: have your Wi-Fi password at hand. Back up the file, comment out only your Wi-Fi interface's lines (leave `lo`), then:

```bash
sudo cp -p /etc/network/interfaces /etc/network/interfaces.bak-ifupdown
sudo ifdown <your-wifi-interface>
sudo nano /etc/network/interfaces      # comment out the Wi-Fi lines with #
sudo systemctl restart NetworkManager
nmtui connect
```

To undo: `sudo cp /etc/network/interfaces.bak-ifupdown /etc/network/interfaces && sudo ifup <your-wifi-interface>`.

## Step 10 · Everyday essentials

```bash
sudo apt install thunar swayidle wl-clipboard cliphist pavucontrol xdg-desktop-portal-gnome wl-mirror
```

- **`xdg-desktop-portal-gnome` only now**, with step 1 done: niri needs it for screen sharing in Meet, Teams or Discord, but without step 1 it drags in all of GNOME (mistake 1). It still installs Nautilus as a dependency: ignore it.
- Copy [`config/xdg-desktop-portal/niri-portals.conf`](config/xdg-desktop-portal/niri-portals.conf) to `~/.config/xdg-desktop-portal/`.
- Copy the scripts in [`local-bin/`](local-bin/) to `~/.local/bin/` and make them executable (`chmod +x`): `lock-screen` (used by swayidle when the lid closes) and `mirror-monitor` (Super+P).
- Make Thunar the default folder handler (on my machine it was Remmina, a remote-desktop app):
  ```bash
  xdg-mime default thunar.desktop inode/directory
  ```
- **Browser:** Debian ships `firefox-esr`; in the video the official Google Chrome .deb was installed, which adds its own repository.
- **Notifications:** Quickshell handles them itself. Don't install mako or dunst, or they'll fight over the same service.

## Step 11 · Optional extras added later

- **Tailscale** (with a widget button to toggle it): official repository from [tailscale.com/download/linux](https://tailscale.com/download/linux), then `sudo tailscale up --operator=$USER` so you can toggle it without `sudo`.
- **Flatpak and Flathub:**
  ```bash
  sudo apt install -y flatpak
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  ```
  Log out and back in so the apps show up in fuzzel.
- **Image viewer** (Ubuntu's): `sudo apt install -y loupe`.
- **Godot 4** for the next video: the official zip from [godotengine.org](https://godotengine.org/download/linux/), checking its SHA-512, with the binary in `~/.local/bin/godot`. Before opening someone else's project for the first time, import its resources or the window stays grey (mistake 14):
  ```bash
  godot --headless --editor --path . --quit && godot --path .
  ```

---

## Mistakes you shouldn't make

We made all of these in the video. With this list you don't have to.

| # | Don't | What happens | Do this instead |
|---|---|---|---|
| 1 | Install `xdg-desktop-portal-gnome` (or any GNOME package) without step 1 | apt pulls in **all of GNOME**, with GNOME Shell, gdm3 and Nautilus, and gdm3 takes over the boot | Step 1 before anything; simulate with `apt-get install -s` to see what a package drags in |
| 2 | Launch `niri-session` from `.bash_profile` without `[[ $- == *i* ]]` | **Black screen**: `niri-session` opens a login shell that reads `.bash_profile` again and launches niri again, in a loop | The condition in step 4. If it already happened: `Ctrl+Alt+F2`, fix the file and reboot |
| 3 | Uninstall "leftovers" without reading the list | You nearly lose your terminal and launcher | Always check what will be removed; mark what you want as manual (`apt-mark manual alacritty fuzzel`) |
| 4 | Trust niri's example config as is | Some shortcuts call programs you don't have and do nothing | Step 6 |
| 5 | Use graphical installers without a polkit agent | They fail with error 127 and no password window | Step 7 |
| 6 | Assume brightness has permissions | "Permission denied" even if you're in the `video` group | The udev rule in step 6 |
| 7 | Build Quickshell against Debian 13's Wayland protocols | The build fails | Local copy of wayland-protocols 1.50, step 8 |
| 8 | Forget `qt6-wayland` | Quickshell starts but the widget doesn't sit on the desktop | Install it with the dependencies |
| 9 | Move Wi-Fi to NetworkManager without checking how it's configured | It stays *unmanaged*, or you end up half offline | Step 9: back up the file, have the Wi-Fi password ready, then `nmtui` |
| 10 | Use `place-within-backdrop` for the wallpaper without a transparent layout background | **The wallpaper disappears**: niri paints the workspaces on top, in grey | `background-color "transparent"` in `layout` |
| 11 | Check visuals with a copy of the widget drawn above everything | It looks fine, but not on the real desktop | Always check on an empty workspace, the way you'll really see it |
| 12 | Leave the external monitor next to the laptop when mirroring | The mouse escapes to the other screen | Keep their positions apart (`x=20000`) |
| 13 | Use swaylock as is on a laptop | When you open the lid it shows "verifying" and "wrong" and won't let you type: the key that wakes the laptop counts as an empty attempt, and swaylock shows no field | Quickshell's lock screen (`LockScreen.qml`) |
| 14 | Open someone else's Godot project straight away the first time | Grey window and resource errors | Import first, step 11 |
| 15 | Leave dozens of terminals open with finished commands | Claude can't open more tabs to run commands | Close them when they're done |
| 16 | Ask for "a widget" without saying with what | Claude picks another tool (in the video it started with waybar) | Name the tool: "use Quickshell" |
| 17 | Show the login URL and code, the Wi-Fi password or name, or your Tailscale addresses in a video or screenshot | Private data goes public | Blur them when editing |

## If you ask Claude to do it

- Claude **can't see the screen** on Linux: it works by editing files and running commands. If something looks wrong, **describe it in words**. It can read a screenshot if you ask.
- It can't type your `sudo` password: it gives you the command and you run it. **Read what each command does before running it.**
- Ask for one thing at a time and check the result before the next. The best moments in the video came from lines like "it needs adjusting" or "what else do you think we need?".
- Ask it to back up every config file before changing it. In the video that's what let us roll back several times.
