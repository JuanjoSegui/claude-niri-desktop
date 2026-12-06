#!/bin/bash
# Step 3 (root): removes GNOME and extras, and makes the PC log in by itself
# on tty1 -> niri -> Claude Desktop.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
USUARIO="${SUDO_USER:?Run with sudo from your user}"
HOME_U="$(getent passwd "$USUARIO" | cut -d: -f6)"

# 1) Remove GNOME (pulled in by xdg-desktop-portal-gnome), waybar, mako and swaylock
apt-get purge -y xdg-desktop-portal-gnome waybar mako-notifier swaylock \
  gdm3 gnome-shell gnome-session gnome-control-center nautilus gnome-settings-daemon \
  mutter-common gnome-remote-desktop gnome-user-share gnome-online-accounts \
  gnome-browser-connector gnome-sushi gnome-user-docs
apt-mark manual xdg-desktop-portal-gtk claude-desktop alacritty fuzzel
apt-get autoremove --purge -y
# Stop apt from installing recommended packages on its own
echo 'APT::Install-Recommends "false";' > /etc/apt/apt.conf.d/99no-recommends
systemctl set-default multi-user.target

# 2) Autologin on tty1
install -d /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $USUARIO --noclear %I \$TERM
EOF
systemctl daemon-reload

# 3) Logging in on tty1 starts niri (which opens Claude Desktop)
PROFILE="$HOME_U/.bash_profile"
if ! grep -q 'niri-session' "$PROFILE" 2>/dev/null; then
  cat >> "$PROFILE" <<'EOF'

[ -f ~/.bashrc ] && . ~/.bashrc
# Logging in on tty1 starts niri -> Claude Desktop
if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
    exec niri-session
fi
EOF
  chown "$USUARIO:" "$PROFILE"
fi
echo "OK: step 3 done. Reboot with: sudo reboot"
