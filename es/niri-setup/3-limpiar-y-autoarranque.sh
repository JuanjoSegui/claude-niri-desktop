#!/bin/bash
# Paso 3 (root): quita GNOME y extras, y configura que al encender el PC
# se inicie sesión solo en tty1 -> niri -> Claude Desktop.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Ejecuta con sudo"; exit 1; }
USUARIO="${SUDO_USER:?Ejecuta con sudo desde tu usuario}"
HOME_U="$(getent passwd "$USUARIO" | cut -d: -f6)"

# 1) Fuera GNOME (arrastrado por xdg-desktop-portal-gnome), waybar, mako y swaylock
apt-get purge -y xdg-desktop-portal-gnome waybar mako-notifier swaylock \
  gdm3 gnome-shell gnome-session gnome-control-center nautilus gnome-settings-daemon \
  mutter-common gnome-remote-desktop gnome-user-share gnome-online-accounts \
  gnome-browser-connector gnome-sushi gnome-user-docs
apt-mark manual xdg-desktop-portal-gtk claude-desktop alacritty fuzzel
apt-get autoremove --purge -y
# Que apt no vuelva a meter recomendados por su cuenta
echo 'APT::Install-Recommends "false";' > /etc/apt/apt.conf.d/99no-recommends
systemctl set-default multi-user.target

# 2) Autologin en tty1
install -d /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $USUARIO --noclear %I \$TERM
EOF
systemctl daemon-reload

# 3) Al entrar en tty1 se lanza niri (que abre Claude Desktop)
PROFILE="$HOME_U/.bash_profile"
if ! grep -q 'niri-session' "$PROFILE" 2>/dev/null; then
  cat >> "$PROFILE" <<'EOF'

[ -f ~/.bashrc ] && . ~/.bashrc
# Al iniciar sesión en tty1 arranca niri -> Claude Desktop
if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
    exec niri-session
fi
EOF
  chown "$USUARIO:" "$PROFILE"
fi
echo "OK: paso 3 completado. Reinicia con: sudo reboot"
