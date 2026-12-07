# Pasos: de un Debian vacío a un escritorio a medida con niri, Claude Desktop y un widget de Quickshell

> English version: [../STEPS.md](../STEPS.md)

Esta es la guía detallada de lo que se hizo en el vídeo «La personalización extrema ha llegado a tu PC». Parte de un **Debian 13 sin escritorio** y termina en un escritorio con niri, Claude Desktop que se abre al arrancar, un widget hecho con Quickshell (reloj, calendario, batería, volumen, brillo, wifi, Bluetooth y notificaciones), una pantalla de bloqueo propia y un panel con los atajos de teclado.

![Resultado final](../screenshots/desktop.png)

| Pantalla de bloqueo | Panel de atajos |
|---|---|
| ![Pantalla de bloqueo](../screenshots/lock-screen.png) | ![Panel de atajos](../screenshots/shortcuts.png) |

En el vídeo todo esto lo hizo **Claude** a partir de peticiones en lenguaje normal, y yo solo tecleaba las contraseñas de `sudo`. Aquí están los comandos reales para que puedas hacerlo a mano o para que se los pidas a Claude paso a paso. Al final tienes la lista de **errores que no debes cometer**: los cometimos todos.

## Antes de empezar

- **Probado en:** ThinkPad con Intel UHD 620, Debian 13 «trixie», niri v26.04, Quickshell v0.3.2, Claude Desktop 6.28899.6 (noviembre de 2026). Con otras versiones algún paso puede cambiar.
- **Necesitas:** permisos de `sudo`, conexión a internet y unos 10 GB libres (la compilación de niri y de Quickshell ocupa bastante).
- **Tiempo:** unas 2 o 3 horas la primera vez; las compilaciones son lo más lento.
- **Pantallas y teclado:** [`config/niri/config.kdl`](config/niri/config.kdl) usa los nombres de mis pantallas (`eDP-1`, `HDMI-A-1`, `HDMI-A-2`) y el teclado EE. UU. internacional. Cámbialos por los tuyos. Los nombres de tus pantallas salen con `niri msg outputs`.
- **Los scripts de [`niri-setup/`](niri-setup/) son los originales del vídeo y tienen dos fallos dentro** (ver los errores 1 y 2). Usa los comandos corregidos de esta guía, no esos scripts tal cual.

---

## Paso 0 · Instalar Debian 13 sin escritorio

1. Descarga la imagen **netinst** de Debian 13 desde [debian.org](https://www.debian.org/distrib/netinst) e instálala.
2. En la pantalla de **selección de programas (tasksel)**, desmarca todo menos **«utilidades estándar del sistema»**. Nada de GNOME, KDE ni ningún otro entorno.
3. Conéctate a internet. Si puedes, instala ya **NetworkManager** para la wifi (en el vídeo la wifi quedó configurada con ifupdown y luego hubo que migrarla, ver el error 9):
   ```bash
   sudo apt install network-manager
   sudo nmtui
   ```
4. Instala **Claude Code** (la versión de terminal) siguiendo la [guía oficial de instalación](https://code.claude.com/docs). Arráncalo con `claude` e inicia sesión.

Desde aquí, si lo haces como en el vídeo, el primer mensaje a Claude fue:

> Quiero un escritorio con niri en el que arranques tú. Instala niri, añade el repositorio oficial de Claude Desktop, instálalo y haz que niri lo abra al iniciar.

## Paso 1 · Que apt no instale «recomendados» (hazlo lo primero)

Esto evita que un paquete arrastre un escritorio entero sin que lo pidas (error 1):

```bash
echo 'APT::Install-Recommends "false";' | sudo tee /etc/apt/apt.conf.d/99no-recommends
```

## Paso 2 · Paquetes base y Claude Desktop

Dependencias para compilar niri, la terminal (alacritty), el lanzador (fuzzel) y lo mínimo para Claude Desktop. **Fíjate en que no aparece `xdg-desktop-portal-gnome`, ni waybar, ni mako.**

```bash
sudo apt-get update
sudo apt-get install -y curl gnupg git ca-certificates build-essential pkg-config clang \
  libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev libwayland-dev libinput-dev \
  libdbus-1-dev libsystemd-dev libseat-dev libpipewire-0.3-dev libpango1.0-dev libdisplay-info-dev \
  libxcb1-dev libxcb-cursor-dev libxcb-composite0-dev libxcb-res0-dev \
  xwayland alacritty fuzzel gnome-keyring xdg-desktop-portal-gtk \
  mesa-vulkan-drivers libgl1-mesa-dri fonts-noto-core seatd
```

Repositorio oficial de Claude Desktop ([documentación](https://code.claude.com/docs/en/desktop-linux)). El script **comprueba la huella de la clave** antes de añadir el repositorio:

```bash
sudo bash -c '
set -e
KEY=/usr/share/keyrings/claude-desktop-archive-keyring.asc
curl -fsSLo "$KEY" https://downloads.claude.ai/claude-desktop/key.asc
FPR=$(gpg --show-keys --with-colons "$KEY" | awk -F: "/^fpr/{print \$10; exit}")
[ "$FPR" = "31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE" ] || { echo "Huella inesperada: $FPR"; rm -f "$KEY"; exit 1; }
echo "deb [arch=amd64,arm64 signed-by=$KEY] https://downloads.claude.ai/claude-desktop/apt/stable stable main" > /etc/apt/sources.list.d/claude-desktop.list
apt-get update && apt-get install -y claude-desktop
'
sudo usermod -aG kvm,video,input "$USER"
```

Compara la huella con la de la documentación oficial antes de fiarte de ella. `gnome-keyring` no es un escritorio: es donde Claude Desktop guarda tu sesión para que no tengas que iniciarla cada vez.

## Paso 3 · Compilar niri y xwayland-satellite

niri no está en los repositorios de Debian 13, así que se compila desde el código. Primero, Rust:

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
```

Descarga la última versión publicada de cada uno y compílalos (unos 6 minutos en un portátil de 8 hilos):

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

Instálalos en el sistema. Es el script [`niri-setup/2-instalar-niri.sh`](niri-setup/2-instalar-niri.sh), que no tiene fallos:

```bash
sudo bash ~/niri-setup/2-instalar-niri.sh
```

(Copia antes ese script a `~/niri-setup/`.) xwayland-satellite sirve para abrir apps antiguas de X11 dentro de niri.

## Paso 4 · Arrancar solo: autologin en tty1 → niri → Claude Desktop

Inicio de sesión automático en la primera consola:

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

Y que al entrar en tty1 se lance niri. Añade esto al final de `~/.bash_profile`. **La parte `[[ $- == *i* ]]` es imprescindible**, sin ella el portátil se queda en negro (error 2):

```bash
[ -f ~/.bashrc ] && . ~/.bashrc
# Al iniciar sesión en tty1 arranca niri -> Claude Desktop
# (solo en shell interactivo: niri-session relanza un shell de login y si no entraría en bucle)
if [[ $- == *i* ]] && [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = /dev/tty1 ]; then
    exec niri-session
fi
```

## Paso 5 · La configuración de niri

Copia [`config/niri/config.kdl`](config/niri/config.kdl) a `~/.config/niri/config.kdl` y ajusta las pantallas y el teclado. Arranca Quickshell desde `~/.local/bin/quickshell`, que es donde lo instala el paso 8. Lo importante que lleva:

- **Teclado EE. UU. internacional con ñ** (`layout "us"`, `variant "intl"`): la ñ sale con `AltGr+n` o con `~` y luego `n`, y las tildes con `'` y la vocal. Si tu teclado es español, pon `layout "es"` y quita `variant`.
- **Claude Desktop al arrancar**, maximizado, y se vuelve a abrir solo si lo cierras.
- **Fondo de layout transparente** (`background-color "transparent"` dentro de `layout`), para que se vea el fondo de Quickshell (error 10).
- **Pantallas separadas** (el portátil en `x=0` y el monitor externo en `x=20000`), para el espejo (error 12).
- Lo que arranca con niri: agente de polkit, Quickshell, swayidle y el historial del portapapeles.

Compruébala antes de reiniciar:

```bash
niri validate
```

niri recarga la configuración sola al guardar: no hace falta reiniciar para ver los cambios. Ahora reinicia una vez para probar el arranque automático:

```bash
sudo reboot
```

Si se queda en negro: `Ctrl+Alt+F2`, inicia sesión ahí y revisa el paso 4.

## Paso 6 · Que funcionen todos los atajos

La configuración de ejemplo de niri llama a programas que no vienen instalados:

```bash
sudo apt install -y swaylock playerctl brightnessctl
```

(`orca` es el lector de pantalla: instálalo si lo usas.) Las teclas de **brillo** darán «Permission denied» hasta que añadas esta regla de udev:

```bash
echo 'ACTION=="add", SUBSYSTEM=="backlight", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"' | sudo tee /etc/udev/rules.d/90-backlight.rules
sudo udevadm trigger --subsystem-match=backlight --action=add
```

Atajos principales: **Super+T** terminal · **Super+D** lanzador · **Super+Alt+L** bloquear · **Super+Shift+C** historial del portapapeles · **Super+P** espejo en el monitor externo · **Super+O** vista general · **Super+Shift+E** salir.

## Paso 7 · Agente de polkit (ventana de contraseña)

niri no trae nada que muestre la ventana de «escribe tu contraseña» cuando una app pide permisos. Sin esto, instaladores como ArtCraft Launcher fallan con el error 127 (error 5):

```bash
sudo apt install mate-polkit
```

En `config.kdl` ya está `spawn-at-startup "/usr/libexec/polkit-mate-authentication-agent-1"`. Ocupa unos 68 KB y no instala el escritorio MATE.

## Paso 8 · Quickshell (el widget)

Quickshell no está en Debian 13: se compila. Dependencias:

```bash
sudo apt install cmake ninja-build qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev \
  qt6-wayland-dev qt6-wayland-private-dev qt6-shadertools-dev qt6-svg-dev spirv-tools wayland-protocols libwayland-dev \
  libcli11-dev libjemalloc-dev libpipewire-0.3-dev libdrm-dev libgbm-dev libvulkan-dev libpam0g-dev \
  libpolkit-agent-1-dev libpolkit-gobject-1-dev libglib2.0-dev libxcb1-dev \
  qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-window \
  qml6-module-qtquick-templates qml6-module-qtqml-workerscript upower iw fonts-material-design-icons-iconfont \
  qt6-wayland
```

**`qt6-wayland` es imprescindible**: sin él Quickshell arranca como si estuviera en X11 y no puede colocarse en el escritorio (error 8).

Los protocolos de Wayland de Debian 13 son demasiado antiguos para Quickshell 0.3.2, así que se usa una copia local de la versión 1.50 sin tocar el sistema (error 7):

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

Compila e instala en `~/.local` (sin `sudo`):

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

Copia el widget y su pantalla de bloqueo:

```bash
mkdir -p ~/.config/quickshell/scripts
cp config/quickshell/shell.qml config/quickshell/Bloqueo.qml ~/.config/quickshell/
cp config/quickshell/scripts/niri-binds.py ~/.config/quickshell/scripts/
```

Guarda tu fondo como `~/.config/quickshell/wallpaper.png` (el RPG del vídeo no está incluido). Los colores están al principio de `shell.qml`. Quickshell aplica los cambios al guardar.

Qué hace el widget: reloj y fecha, botón **⌨ Atajos** (lee tu `config.kdl` y te muestra los atajos agrupados y en español), botones de bloquear, suspender, reiniciar y apagar (reiniciar y apagar piden un segundo clic), calendario de lunes a domingo, batería, volumen (clic: mezclador), brillo, iconos de wifi (clic: nmtui) y Bluetooth (clic: Blueman; clic derecho: encender o apagar), campana de notificaciones con historial y modo no molestar.

**Pantalla de bloqueo:** `Bloqueo.qml` sustituye a swaylock, con un campo de contraseña siempre visible. Comprueba la contraseña con PAM usando `/etc/pam.d/swaylock`, que instala el paquete swaylock: déjalo instalado. Se bloquea con el botón 🔒, con `qs ipc call bloqueo lock` o al cerrar la tapa (paso 10).

## Paso 9 · Wifi y Bluetooth con NetworkManager y Blueman

Los iconos del widget abren `nmtui` y Blueman:

```bash
sudo apt install network-manager blueman
```

**Si tu wifi la configuró el instalador de Debian con ifupdown** (mira si aparece en `/etc/network/interfaces`), NetworkManager la verá como *unmanaged* y no la gestionará. Para pasarla a NetworkManager, **se corta la conexión un momento**: ten a mano la contraseña de tu wifi. Haz una copia del archivo, comenta solo las líneas de tu interfaz wifi (deja `lo`) y luego:

```bash
sudo cp -p /etc/network/interfaces /etc/network/interfaces.bak-ifupdown
sudo ifdown <tu-interfaz-wifi>
sudo nano /etc/network/interfaces      # comenta con # las líneas de la wifi
sudo systemctl restart NetworkManager
nmtui connect
```

Para volver atrás: `sudo cp /etc/network/interfaces.bak-ifupdown /etc/network/interfaces && sudo ifup <tu-interfaz-wifi>`.

## Paso 10 · Lo que hace falta para el día a día

```bash
sudo apt install thunar swayidle wl-clipboard cliphist pavucontrol xdg-desktop-portal-gnome wl-mirror
```

- **`xdg-desktop-portal-gnome` solo ahora**, con el paso 1 ya hecho: es necesario para compartir pantalla en Meet, Teams o Discord con niri, pero sin el paso 1 arrastra GNOME entero (error 1). Aun así instala Nautilus como dependencia: ignóralo.
- Copia [`config/xdg-desktop-portal/niri-portals.conf`](config/xdg-desktop-portal/niri-portals.conf) a `~/.config/xdg-desktop-portal/`.
- Copia los scripts de [`local-bin/`](local-bin/) a `~/.local/bin/` y hazlos ejecutables (`chmod +x`): `bloquear-pantalla` (lo usa swayidle al cerrar la tapa) y `espejo-monitor` (Super+P).
- Pon Thunar como gestor de carpetas predeterminado (en mi caso lo era Remmina, un programa de escritorio remoto):
  ```bash
  xdg-mime default thunar.desktop inode/directory
  ```
- **Navegador:** Debian trae `firefox-esr`; en el vídeo se instaló el .deb oficial de Google Chrome, que añade su propio repositorio.
- **Notificaciones:** las hace el propio Quickshell. No instales mako ni dunst, o se pelearán por el mismo servicio.

## Paso 11 · Opcionales que se hicieron después

- **Tailscale** (botón en el widget para activarlo): repositorio oficial desde [tailscale.com/download/linux](https://tailscale.com/download/linux), luego `sudo tailscale up --operator=$USER` para poder activarlo y desactivarlo sin `sudo`.
- **Flatpak y Flathub:**
  ```bash
  sudo apt install -y flatpak
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  ```
  Cierra sesión y vuelve a entrar para que las apps salgan en fuzzel.
- **Visor de imágenes** (el de Ubuntu): `sudo apt install -y loupe`.
- **Godot 4** para el siguiente vídeo: el zip oficial de [godotengine.org](https://godotengine.org/download/linux/), comprobando su SHA-512, con el ejecutable en `~/.local/bin/godot`. Antes de abrir por primera vez un proyecto que no es tuyo, importa sus recursos o se quedará en gris (error 14):
  ```bash
  godot --headless --editor --path . --quit && godot --path .
  ```

---

## Errores que no hay que cometer

Los cometimos todos en el vídeo. Con esta lista no tendrías por qué repetirlos.

| # | No hagas esto | Qué pasa | Haz esto |
|---|---|---|---|
| 1 | Instalar `xdg-desktop-portal-gnome` (o cualquier paquete de GNOME) sin el paso 1 | apt mete **GNOME entero** con GNOME Shell, gdm3 y Nautilus, y gdm3 se queda con el arranque | Paso 1 antes de nada; simula con `apt-get install -s` para ver qué arrastra un paquete |
| 2 | Lanzar `niri-session` desde `.bash_profile` sin `[[ $- == *i* ]]` | **Pantalla negra**: `niri-session` abre un shell de login que vuelve a leer `.bash_profile` y lanza otra vez niri, en bucle | La condición del paso 4. Si ya te pasó: `Ctrl+Alt+F2`, corrige el archivo y reinicia |
| 3 | Desinstalar «lo que sobra» sin mirar la lista | Casi te quedas sin terminal ni lanzador | Revisa siempre qué se va a desinstalar; marca como manuales los que quieres (`apt-mark manual alacritty fuzzel`) |
| 4 | Dar por buena la configuración de ejemplo de niri | Hay atajos que llaman a programas que no tienes y no hacen nada | Paso 6 |
| 5 | Usar instaladores gráficos sin agente de polkit | Fallan con el error 127, sin ventana de contraseña | Paso 7 |
| 6 | Fiarte del permiso del brillo | «Permission denied» aunque estés en el grupo `video` | La regla de udev del paso 6 |
| 7 | Compilar Quickshell con los protocolos de Wayland de Debian 13 | Falla la compilación | Copia local de wayland-protocols 1.50, paso 8 |
| 8 | Olvidar `qt6-wayland` | Quickshell arranca, pero el widget no se coloca en el escritorio | Instálalo con las dependencias |
| 9 | Pasar la wifi a NetworkManager sin mirar cómo está configurada | Se queda *unmanaged* o te quedas sin internet a medias | Paso 9: copia del archivo, contraseña de la wifi a mano, y luego `nmtui` |
| 10 | Usar `place-within-backdrop` para el fondo sin fondo de layout transparente | **El fondo desaparece**: niri pinta los espacios de trabajo encima, en gris | `background-color "transparent"` en `layout` |
| 11 | Hacer comprobaciones visuales con una copia del widget por encima de todo | Parece que todo va bien, pero en el escritorio real no | Comprueba siempre en un espacio de trabajo vacío, como lo verás de verdad |
| 12 | Dejar el monitor externo pegado al portátil cuando haces espejo | El ratón se escapa a la otra pantalla | Separa sus posiciones (`x=20000`) |
| 13 | Usar swaylock tal cual en un portátil | Al abrir la tapa sale «verifying» y «wrong» sin dejarte escribir: la tecla con la que despiertas cuenta como intento vacío, y swaylock no muestra campo | La pantalla de bloqueo de Quickshell (`Bloqueo.qml`) |
| 14 | Abrir un proyecto de Godot ajeno por primera vez directamente | Ventana gris y errores de recursos | Importar antes, paso 11 |
| 15 | Dejar abiertas decenas de terminales con comandos que ya terminaron | Claude no puede abrir más pestañas para lanzar comandos | Ciérralas cuando acaben |
| 16 | Pedir «ponme un widget» sin decir con qué | Claude elige otra herramienta (en el vídeo empezó con waybar) | Di la herramienta: «usa Quickshell» |
| 17 | Mostrar en un vídeo o captura la URL y el código del login, la contraseña o el nombre de la wifi, o las direcciones de Tailscale | Datos privados publicados | Tápalos al editar |

## Si se lo pides a Claude

- Claude **no ve la pantalla** en Linux: trabaja editando archivos y ejecutando comandos. Si algo se ve mal, **descríbeselo con palabras**. Puede leer una captura si se la pides.
- No puede escribir tu contraseña de `sudo`: te deja el comando y lo ejecutas tú. **Lee lo que hace cada comando antes de lanzarlo.**
- Pide una cosa cada vez y comprueba el resultado antes de la siguiente. Los mejores momentos del vídeo salieron de frases como «hay que ajustarlo» o «¿qué más crees que podemos necesitar?».
- Pídele que haga copia de cada archivo de configuración antes de cambiarlo. En el vídeo así se pudo volver atrás varias veces.
