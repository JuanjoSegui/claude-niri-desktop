#!/bin/bash
# Paso 1 (root): dependencias de compilación de niri, apps del escritorio y Claude Desktop (repo oficial)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Ejecuta con sudo"; exit 1; }
USUARIO="${SUDO_USER:?Ejecuta con sudo desde tu usuario}"

apt-get update
apt-get install -y curl gnupg git ca-certificates build-essential pkg-config clang \
  libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev libwayland-dev libinput-dev \
  libdbus-1-dev libsystemd-dev libseat-dev libpipewire-0.3-dev libpango1.0-dev libdisplay-info-dev \
  libxcb1-dev libxcb-cursor-dev libxcb-composite0-dev libxcb-res0-dev \
  xwayland alacritty fuzzel swaylock mako-notifier waybar \
  gnome-keyring xdg-desktop-portal-gnome xdg-desktop-portal-gtk \
  mesa-vulkan-drivers libgl1-mesa-dri fonts-noto-core seatd

# --- Repositorio oficial de Claude Desktop (https://code.claude.com/docs/en/desktop-linux) ---
KEY=/usr/share/keyrings/claude-desktop-archive-keyring.asc
curl -fsSLo "$KEY" https://downloads.claude.ai/claude-desktop/key.asc
FPR=$(gpg --show-keys --with-colons "$KEY" | awk -F: '/^fpr/{print $10; exit}')
if [ "$FPR" != "31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE" ]; then
  echo "ERROR: huella de la clave inesperada: $FPR"; rm -f "$KEY"; exit 1
fi
echo "deb [arch=amd64,arm64 signed-by=$KEY] https://downloads.claude.ai/claude-desktop/apt/stable stable main" \
  > /etc/apt/sources.list.d/claude-desktop.list
apt-get update
apt-get install -y claude-desktop

# Cowork usa KVM
usermod -aG kvm,video,input "$USUARIO"
echo "OK: paso 1 completado"
