#!/bin/bash
# Paso 2 (root): instala niri y xwayland-satellite compilados en ~/niri-setup
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Ejecuta con sudo"; exit 1; }
D="$(dirname "$(readlink -f "$0")")"
R="$D/niri/resources"

install -Dm755 "$D/niri/target/release/niri"                             /usr/local/bin/niri
install -Dm755 "$D/xwayland-satellite/target/release/xwayland-satellite" /usr/local/bin/xwayland-satellite
install -Dm755 "$R/niri-session"          /usr/local/bin/niri-session
install -Dm644 "$R/niri.desktop"          /usr/local/share/wayland-sessions/niri.desktop
install -Dm644 "$R/niri-portals.conf"     /usr/local/share/xdg-desktop-portal/niri-portals.conf
install -Dm644 "$R/niri.service"          /etc/systemd/user/niri.service
install -Dm644 "$R/niri-shutdown.target"  /etc/systemd/user/niri-shutdown.target
systemctl daemon-reload
echo "OK: niri $(/usr/local/bin/niri --version) instalado"
