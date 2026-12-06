// Escritorio para niri: fondo de pantalla, widget (hora, calendario, batería, volumen,
// brillo, wifi, bluetooth, multimedia, energía), notificaciones y panel de atajos.
// Recargar en caliente: Quickshell recarga solo al guardar este archivo.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Bluetooth

ShellRoot {
    id: root

    // ---------- Fondo de pantalla ----------
    // Pon tu imagen como wallpaper.png junto a este archivo (~/.config/quickshell/)
    readonly property string wallpaper: "file://" + Quickshell.shellDir + "/wallpaper.png"

    // ---------- Tema (sacado del fondo "RPG marabunta") ----------
    // Panel azul marino a juego con el cielo; acento dorado como la espada y el pelo.
    // (el contenedor exterior es totalmente transparente; solo las tarjetas tienen fondo)
    readonly property color card:    "#a60b1e3c"   // tarjetas: azul noche al 65 %
    readonly property color border:  "#59f2c14e"   // borde dorado sutil
    readonly property color line:    "#26ffffff"   // separadores y pistas de barras
    readonly property color hover:   "#33f2c14e"   // fondo de botones al pasar el ratón
    readonly property color fg:      "#fdf6e3"     // texto crema (nubes)
    readonly property color dim:     "#a9bddb"     // texto secundario, azul claro
    readonly property color faint:   "#5ca9bddb"   // días de otros meses
    readonly property color accent:  "#f2a93b"     // dorado anaranjado
    readonly property color accentText: "#0b1e3c"     // texto sobre el acento
    readonly property color good:    "#9ad36a"     // verde colina
    readonly property color warn:    "#f2c14e"     // oro
    readonly property color bad:     "#ff6b5b"     // rojo capa
    readonly property string iconFont: "Material Icons"
    readonly property var es: Qt.locale("es_ES")

    // ---------- Fuentes de datos ----------
    SystemClock { id: clock; precision: SystemClock.Seconds }

    // Volumen (PipeWire): hay que "seguir" el nodo para que sus propiedades estén vivas
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    // Batería (UPower)
    readonly property var bat: UPower.displayDevice

    // Multimedia (MPRIS): el primer reproductor que esté sonando, o el primero que haya
    readonly property var player: {
        const ps = Mpris.players.values;
        return ps.find(p => p.isPlaying) ?? ps[0] ?? null;
    }

    // Bluetooth (BlueZ)
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btDevices: Bluetooth.devices.values.filter(d => d.paired || d.connected)

    // Wifi: no hay NetworkManager, así que se lee con `iw` cada 10 s
    property string wifiSsid: ""
    property int wifiSignal: 0   // dBm
    Process {
        id: wifiProc
        command: ["sh", "-c", "for w in /sys/class/net/*/wireless; do /usr/sbin/iw dev \"$(basename \"$(dirname \"$w\")\")\" link; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ssid = text.match(/SSID: (.*)/);
                const sig = text.match(/signal: (-?\d+)/);
                root.wifiSsid = ssid ? ssid[1].trim() : "";
                root.wifiSignal = sig ? parseInt(sig[1]) : 0;
            }
        }
    }

    // Brillo: se lee y se cambia con brightnessctl
    property int brightness: 0   // %
    Process {
        id: brightProc
        command: ["brightnessctl", "-m", "--class=backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/,(\d+)%,/);
                if (m) root.brightness = parseInt(m[1]);
            }
        }
    }
    function setBrightness(p) {
        root.brightness = Math.max(1, Math.min(100, Math.round(p)));
        Quickshell.execDetached(["brightnessctl", "--class=backlight", "set", root.brightness + "%"]);
    }

    Timer {
        interval: 10000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: { wifiProc.running = true; brightProc.running = true; }
    }

    // ---------- Tailscale (VPN) ----------
    // Estado: "Running" (activo), "Stopped" (apagado), "NeedsLogin", "" (no instalado / sin servicio)
    property string tsState: ""
    property int tsPeers: 0            // otros equipos conectados ahora mismo
    property bool tsBusy: false
    Process {
        id: tsProc
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    root.tsState = s.BackendState || "";
                    root.tsPeers = Object.values(s.Peer || {}).filter(p => p.Online).length;
                } catch (e) { root.tsState = ""; root.tsPeers = 0; }
                root.tsBusy = false;
            }
        }
    }
    Timer {
        interval: 5000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: if (!root.tsBusy) tsProc.running = true
    }
    // Activar / desactivar (tu usuario es "operator" de Tailscale: no hace falta sudo)
    Process {
        id: tsToggle
        onExited: { root.tsBusy = false; tsProc.running = true; }
    }
    function toggleTailscale() {
        if (root.tsState === "NeedsLogin" || root.tsState === "") {
            // Hay que iniciar sesión: terminal con el enlace de Tailscale
            Quickshell.execDetached(["alacritty", "--class", "tailscale", "-e", "sh", "-c",
                "tailscale up --operator=$USER; echo; read -p 'Pulsa Enter para cerrar' x"]);
            return;
        }
        root.tsBusy = true;
        tsToggle.command = root.tsState === "Running" ? ["tailscale", "down"] : ["tailscale", "up"];
        tsToggle.running = true;
    }

    // Atajos de teclado: se leen de ~/.config/niri/config.kdl cada vez que se abre el panel
    property bool shortcutsOpen: false
    property var shortcuts: []
    Process {
        id: shortcutsProc
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/niri-binds.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.shortcuts = JSON.parse(text); }
                catch (e) { root.shortcuts = [{ group: "Error", items: [{ keys: [], desc: "No se pudieron leer los atajos" }] }]; }
            }
        }
    }
    function toggleShortcuts() {
        if (!shortcutsOpen) shortcutsProc.running = true;
        shortcutsOpen = !shortcutsOpen;
    }
    // También desde la terminal o un atajo: qs ipc call atajos toggle
    IpcHandler {
        target: "atajos"
        function toggle(): void { root.toggleShortcuts(); }
    }

    // ---------- Notificaciones (Quickshell hace de servidor de notificaciones) ----------
    property bool dnd: false              // no molestar: se guardan pero no saltan
    property bool notifOpen: false        // panel de historial abierto
    property var popups: []               // notificaciones mostrándose ahora como aviso
    readonly property var history: notifServer.trackedNotifications.values.slice().reverse()

    NotificationServer {
        id: notifServer
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true;                           // se queda en el historial
            if (!root.dnd || n.urgency === NotificationUrgency.Critical)
                root.popups = [n, ...root.popups].slice(0, 4);
        }
    }
    function hidePopup(n) { root.popups = root.popups.filter(p => p !== n); }
    function clearAll() {
        for (const n of notifServer.trackedNotifications.values.slice()) n.dismiss();
        root.popups = [];
    }
    function notifIcon(n) {
        if (n.image) return n.image;
        if (n.appIcon) return n.appIcon.startsWith("/") || n.appIcon.includes("://") ? n.appIcon : Quickshell.iconPath(n.appIcon, true);
        return n.desktopEntry ? Quickshell.iconPath(n.desktopEntry, true) : "";
    }
    IpcHandler {
        target: "notificaciones"
        function toggle(): void { root.notifOpen = !root.notifOpen; }
        function dnd(): void { root.dnd = !root.dnd; }
        function clear(): void { root.clearAll(); }
    }

    // ---------- Pantalla de bloqueo (Bloqueo.qml) ----------
    Bloqueo {
        id: bloqueo
        theme: root
        wallpaper: root.wallpaper
        clockDate: clock.date
    }

    // ---------- Energía ----------
    property string powerConfirm: ""      // acción pendiente de confirmar ("reboot" / "poweroff")
    Timer { id: confirmTimer; interval: 3000; onTriggered: root.powerConfirm = "" }
    function power(action) {
        if (action === "lock") {
            bloqueo.lockNow();
        } else if (action === "suspend") {
            Quickshell.execDetached(["systemctl", "suspend"]);       // swayidle bloquea antes de dormir
        } else if (root.powerConfirm === action) {                   // segundo clic: confirmar
            root.powerConfirm = "";
            Quickshell.execDetached(["systemctl", action]);
        } else {
            root.powerConfirm = action;                              // primer clic: pedir confirmación
            confirmTimer.restart();
        }
    }

    // ---------- Ayudantes ----------
    function batteryIcon() {
        if (!bat || !bat.isPresent) return "battery_unknown";
        const p = bat.percentage * 100;
        if (bat.state === UPowerDeviceState.Charging) return "battery_charging_full";
        if (p > 90) return "battery_full";
        const n = Math.max(0, Math.min(6, Math.floor(p / 100 * 7)));
        return "battery_" + n + "_bar";
    }
    function batteryColor() {
        if (!bat) return dim;
        const p = bat.percentage * 100;
        if (bat.state === UPowerDeviceState.Charging || bat.state === UPowerDeviceState.FullyCharged) return good;
        return p <= 15 ? bad : p <= 30 ? warn : fg;
    }
    function fmtTime(s) {
        if (!s || s <= 0) return "";
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60);
        return h > 0 ? `${h} h ${m} min` : `${m} min`;
    }
    function batteryText() {
        if (!bat || !bat.isPresent) return "Sin batería";
        switch (bat.state) {
        // Textos cortos: comparten fila con los iconos de wifi y Bluetooth
        case UPowerDeviceState.Charging:     return bat.timeToFull > 0 ? "⚡ " + fmtTime(bat.timeToFull) : "Cargando";
        case UPowerDeviceState.FullyCharged: return "Completa";
        case UPowerDeviceState.Discharging:  return bat.timeToEmpty > 0 ? fmtTime(bat.timeToEmpty) : "Descargando";
        case UPowerDeviceState.PendingCharge: return "Sin cargar";
        default: return "Enchufado";
        }
    }
    function wifiIcon() {
        if (!wifiSsid) return "wifi_off";
        if (wifiSignal >= -55) return "network_wifi";
        if (wifiSignal >= -67) return "network_wifi_3_bar";
        if (wifiSignal >= -75) return "network_wifi_2_bar";
        return "network_wifi_1_bar";
    }
    function volIcon() {
        if (!sink || !sink.audio || sink.audio.muted) return "volume_off";
        const v = sink.audio.volume;
        return v < 0.01 ? "volume_mute" : v < 0.5 ? "volume_down" : "volume_up";
    }


    // ---------- Componentes reutilizables ----------
    component Icon: Text {
        font.family: root.iconFont
        font.pixelSize: 18
        color: root.fg
    }
    component Label2: Text {
        color: root.fg
        font.pixelSize: 13
        elide: Text.ElideRight
    }
    // Tarjeta de ancho fijo; todas ocupan la altura de la fila
    component Card: Rectangle {
        default property alias content: inner.data
        property int w: 200
        implicitWidth: w
        implicitHeight: inner.implicitHeight + 20
        Layout.fillHeight: true
        radius: 14
        color: root.card
        border.color: root.border; border.width: 1
        ColumnLayout {
            id: inner
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
            spacing: 6
        }
    }
    component IconButton: Rectangle {
        property string icon
        property color iconColor: root.fg
        property int size: 26
        signal clicked()
        implicitWidth: size; implicitHeight: size; radius: size / 2
        color: ma.containsMouse ? root.hover : "transparent"
        Icon { anchors.centerIn: parent; text: parent.icon; color: parent.iconColor }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }
    component SlimSlider: Slider {
        id: s
        Layout.fillWidth: true
        implicitHeight: 20
        background: Rectangle {
            x: s.leftPadding; y: s.topPadding + s.availableHeight / 2 - height / 2
            width: s.availableWidth; height: 4; radius: 2; color: root.line
            Rectangle { width: s.visualPosition * parent.width; height: parent.height; radius: 2; color: root.accent }
        }
        handle: Rectangle {
            x: s.leftPadding + s.visualPosition * (s.availableWidth - width)
            y: s.topPadding + s.availableHeight / 2 - height / 2
            width: 12; height: 12; radius: 6; color: root.fg
        }
    }

    // ---------- Fondo de pantalla (capa "background", una por monitor) ----------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "quickshell-wallpaper"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "#0b1e3c"

            Image {
                anchors.fill: parent
                source: root.wallpaper
                fillMode: Image.PreserveAspectCrop
                // Se carga a la resolución del monitor, no a 4K, para ahorrar memoria
                sourceSize: Qt.size(modelData.width, modelData.height)
                asynchronous: true
                smooth: true
            }
        }
    }

    // ---------- Ventana del widget: fila horizontal arriba a la derecha (en el cielo) ----------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Bottom          // en el escritorio, detrás de las ventanas
            WlrLayershell.namespace: "quickshell-widget"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore           // no reserva espacio a las ventanas

            anchors { top: true; right: true }
            margins { top: 20; right: 20 }
            implicitWidth: row.implicitWidth
            implicitHeight: row.implicitHeight
            color: "transparent"                          // exterior totalmente transparente

            RowLayout {
                id: row
                anchors.fill: parent
                spacing: 10

                // ---- Hora y fecha ----
                Card {
                    w: 180
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatTime(clock.date, "HH:mm")
                        color: root.fg; font.pixelSize: 46; font.weight: Font.Light
                    }
                    Label2 {
                        Layout.alignment: Qt.AlignHCenter
                        readonly property string raw: root.es.toString(clock.date, "dddd")
                        text: raw.charAt(0).toUpperCase() + raw.slice(1)
                        font.bold: true
                    }
                    Label2 {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.es.toString(clock.date, "d 'de' MMMM 'de' yyyy")
                        color: root.dim; font.pixelSize: 12
                    }
                    // Botón: abre el panel de atajos de teclado
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        implicitWidth: kbRow.implicitWidth + 18; implicitHeight: 26; radius: 13
                        color: kbMa.containsMouse || root.shortcutsOpen ? root.hover : "transparent"
                        border.color: root.border; border.width: 1
                        RowLayout {
                            id: kbRow
                            anchors.centerIn: parent
                            spacing: 5
                            Icon { text: "keyboard"; color: root.accent; font.pixelSize: 16 }
                            Label2 { text: "Atajos"; font.pixelSize: 12 }
                        }
                        MouseArea { id: kbMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.toggleShortcuts() }
                    }
                    // Energía: bloquear, suspender, reiniciar y apagar (estos dos piden un segundo clic)
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 4
                        Repeater {
                            model: [
                                { action: "lock",     icon: "lock" },
                                { action: "suspend",  icon: "bedtime" },
                                { action: "reboot",   icon: "restart_alt" },
                                { action: "poweroff", icon: "power_settings_new" },
                            ]
                            IconButton {
                                required property var modelData
                                readonly property bool confirming: root.powerConfirm === modelData.action
                                icon: modelData.icon
                                iconColor: confirming ? root.bad : root.dim
                                color: confirming ? "#33ff6b5b" : (hovered ? root.hover : "transparent")
                                readonly property bool hovered: pma.containsMouse
                                MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; onClicked: root.power(modelData.action) }
                            }
                        }
                    }
                    Label2 {
                        visible: root.powerConfirm !== ""
                        Layout.alignment: Qt.AlignHCenter
                        text: "Pulsa otra vez para " + (root.powerConfirm === "reboot" ? "reiniciar" : "apagar")
                        color: root.bad; font.pixelSize: 10
                    }
                }

                // ---- Calendario ----
                Card {
                    id: cal
                    w: 210
                    property int month: clock.date.getMonth()
                    property int year: clock.date.getFullYear()
                    function shift(d) {
                        let m = month + d, y = year;
                        if (m < 0) { m = 11; y--; } else if (m > 11) { m = 0; y++; }
                        month = m; year = y;
                    }
                    RowLayout {
                        spacing: 0
                        IconButton { icon: "chevron_left"; size: 22; onClicked: cal.shift(-1) }
                        Label2 {
                            Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                            text: root.es.standaloneMonthName(cal.month) + " " + cal.year
                            font.capitalization: Font.Capitalize; font.bold: true; font.pixelSize: 12
                            MouseArea {   // clic en el mes: volver a hoy
                                anchors.fill: parent
                                onClicked: { cal.month = clock.date.getMonth(); cal.year = clock.date.getFullYear(); }
                            }
                        }
                        IconButton { icon: "chevron_right"; size: 22; onClicked: cal.shift(1) }
                    }
                    // Cuadrícula propia: semana de lunes a domingo, 6 filas x 7 columnas
                    GridLayout {
                        id: grid
                        Layout.fillWidth: true
                        columns: 7; rowSpacing: 1; columnSpacing: 1
                        // Ancho de celda a partir del ancho fijo de la tarjeta
                        readonly property real cell: Math.floor((cal.w - 20 - 6 * columnSpacing) / 7)
                        Repeater {
                            model: ["L", "M", "X", "J", "V", "S", "D"]
                            Text {
                                required property string modelData
                                Layout.preferredWidth: grid.cell
                                text: modelData; color: root.dim; font.pixelSize: 10; font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                        Repeater {
                            model: {
                                const first = new Date(cal.year, cal.month, 1);
                                const offset = (first.getDay() + 6) % 7;   // lunes = 0
                                const days = [];
                                for (let i = 0; i < 42; i++)
                                    days.push(new Date(cal.year, cal.month, 1 - offset + i));
                                return days;
                            }
                            Rectangle {
                                required property var modelData
                                readonly property bool inMonth: modelData.getMonth() === cal.month
                                readonly property bool today: modelData.toDateString() === clock.date.toDateString()
                                Layout.preferredWidth: grid.cell
                                Layout.preferredHeight: 19
                                radius: 9.5
                                color: today ? root.accent : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: parent.modelData.getDate()
                                    font.pixelSize: 11
                                    font.bold: parent.today
                                    color: parent.today ? root.accentText : parent.inMonth ? root.fg : root.faint
                                }
                            }
                        }
                    }
                }

                // ---- Batería, volumen y brillo ----
                Card {
                    w: 270
                    RowLayout {
                        spacing: 6
                        Icon {
                            visible: root.bat && root.bat.isPresent
                            text: root.batteryIcon(); color: root.batteryColor(); font.pixelSize: 22
                        }
                        ColumnLayout {
                            visible: root.bat && root.bat.isPresent
                            spacing: 0; Layout.fillWidth: true
                            Label2 { text: Math.round((root.bat?.percentage ?? 0) * 100) + " %"; font.bold: true; font.pixelSize: 15 }
                            Label2 { text: root.batteryText(); color: root.dim; font.pixelSize: 11; Layout.fillWidth: true }
                        }
                        Item { Layout.fillWidth: true; visible: !(root.bat && root.bat.isPresent) }

                        // Wifi: clic abre nmtui (NetworkManager) para elegir red
                        IconButton {
                            size: 30
                            icon: root.wifiIcon()
                            iconColor: root.wifiSsid ? root.accent : root.dim
                            onClicked: Quickshell.execDetached(["alacritty", "--class", "nmtui", "-e", "nmtui", "connect"])
                        }
                        // Bluetooth: clic abre Blueman; clic derecho enciende/apaga el adaptador.
                        // El puntito verde indica que hay algún dispositivo conectado.
                        IconButton {
                            id: btBtn
                            size: 30
                            readonly property bool anyConnected: root.btDevices.some(d => d.connected)
                            icon: !root.btAdapter ? "bluetooth_disabled"
                                : !root.btAdapter.enabled ? "bluetooth_disabled"
                                : anyConnected ? "bluetooth_connected" : "bluetooth"
                            iconColor: root.btAdapter?.enabled ? root.accent : root.dim
                            onClicked: Quickshell.execDetached(["blueman-manager"])
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: if (root.btAdapter) root.btAdapter.enabled = !root.btAdapter.enabled
                            }
                            Rectangle {
                                visible: btBtn.anyConnected
                                width: 7; height: 7; radius: 3.5; color: root.good
                                anchors { right: parent.right; bottom: parent.bottom; margins: 3 }
                            }
                        }
                        // Tailscale: clic activa/desactiva; clic derecho muestra tus equipos
                        IconButton {
                            id: tsBtn
                            size: 30
                            icon: root.tsBusy ? "sync" : "vpn_lock"
                            iconColor: root.tsState === "Running" ? root.accent
                                     : root.tsState === "NeedsLogin" ? root.bad : root.dim
                            opacity: root.tsBusy ? 0.6 : 1
                            onClicked: root.toggleTailscale()
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: Quickshell.execDetached(["alacritty", "--class", "tailscale", "-e", "sh", "-c",
                                    "tailscale status; echo; read -p 'Pulsa Enter para cerrar' x"])
                            }
                            Rectangle {   // puntito verde: hay otros equipos conectados
                                visible: root.tsState === "Running" && root.tsPeers > 0
                                width: 7; height: 7; radius: 3.5; color: root.good
                                anchors { right: parent.right; bottom: parent.bottom; margins: 3 }
                            }
                        }
                        // Notificaciones: clic abre el historial; clic derecho activa "no molestar"
                        IconButton {
                            size: 30
                            icon: root.dnd ? "notifications_off" : root.history.length > 0 ? "notifications_active" : "notifications"
                            iconColor: root.dnd ? root.dim : root.history.length > 0 ? root.accent : root.fg
                            onClicked: root.notifOpen = !root.notifOpen
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: root.dnd = !root.dnd
                            }
                            Rectangle {   // contador
                                visible: root.history.length > 0
                                anchors { right: parent.right; top: parent.top }
                                width: Math.max(14, countText.implicitWidth + 6); height: 14; radius: 7
                                color: root.bad
                                Text {
                                    id: countText
                                    anchors.centerIn: parent
                                    text: root.history.length > 9 ? "9+" : root.history.length
                                    color: "white"; font.pixelSize: 9; font.bold: true
                                }
                            }
                        }
                    }
                    Rectangle {
                        visible: root.bat && root.bat.isPresent
                        Layout.fillWidth: true; height: 4; radius: 2; color: root.line
                        Rectangle {
                            width: parent.width * (root.bat?.percentage ?? 0); height: 4; radius: 2
                            color: root.batteryColor()
                        }
                    }
                    Item { implicitHeight: 4 }
                    RowLayout {
                        spacing: 2
                        IconButton {
                            // Clic: mezclador de audio (pavucontrol). Clic derecho: silenciar.
                            icon: root.volIcon()
                            iconColor: root.sink?.audio?.muted ? root.bad : root.fg
                            onClicked: Quickshell.execDetached(["pavucontrol"])
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                            }
                        }
                        SlimSlider {
                            from: 0; to: 1
                            value: root.sink?.audio?.volume ?? 0
                            onMoved: if (root.sink?.audio) root.sink.audio.volume = value
                        }
                        Label2 { text: Math.round((root.sink?.audio?.volume ?? 0) * 100) + "%"; color: root.dim; font.pixelSize: 11; Layout.preferredWidth: 32; horizontalAlignment: Text.AlignRight }
                    }
                    RowLayout {
                        spacing: 2
                        IconButton { icon: "brightness_6" }
                        SlimSlider {
                            from: 1; to: 100
                            value: root.brightness
                            onMoved: root.setBrightness(value)
                        }
                        Label2 { text: root.brightness + "%"; color: root.dim; font.pixelSize: 11; Layout.preferredWidth: 32; horizontalAlignment: Text.AlignRight }
                    }
                }

                // ---- Multimedia (solo si hay algo reproduciéndose) ----
                Card {
                    w: 190
                    visible: root.player !== null
                    Icon { text: "music_note"; color: root.accent; Layout.alignment: Qt.AlignHCenter }
                    Label2 { text: root.player?.trackTitle || "Sin título"; font.bold: true; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter }
                    Label2 {
                        text: root.player?.trackArtist || root.player?.identity || ""
                        color: root.dim; font.pixelSize: 11; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        IconButton { icon: "skip_previous"; onClicked: root.player?.previous() }
                        IconButton { icon: root.player?.isPlaying ? "pause" : "play_arrow"; onClicked: root.player?.togglePlaying() }
                        IconButton { icon: "skip_next"; onClicked: root.player?.next() }
                    }
                }
            }
        }
    }

    // ---------- Panel de atajos de teclado (capa "overlay", encima de todo) ----------
    PanelWindow {
        id: shortcutsWin
        visible: root.shortcutsOpen
        screen: Quickshell.screens[0]

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-atajos"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // para cerrar con Esc
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#99050d1c"                                         // oscurece el escritorio

        // Reparte los grupos en 3 columnas equilibradas por número de filas
        readonly property var columns: {
            const cols = [[], [], []], h = [0, 0, 0];
            for (const g of root.shortcuts) {
                const i = h.indexOf(Math.min(...h));
                cols[i].push(g);
                h[i] += g.items.length + 2;
            }
            return cols;
        }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.shortcutsOpen = false

            // Clic fuera del panel: cerrar
            MouseArea { anchors.fill: parent; onClicked: root.shortcutsOpen = false }

            Rectangle {
                id: sheet
                anchors.centerIn: parent
                width: Math.min(parent.width - 80, 1180)
                height: Math.min(parent.height - 80, content.implicitHeight + 40)
                radius: 18
                color: "#f00b1e3c"
                border.color: root.border; border.width: 1

                MouseArea { anchors.fill: parent }   // que los clics dentro no cierren

                ColumnLayout {
                    id: content
                    anchors { fill: parent; margins: 20 }
                    spacing: 14

                    // Cabecera
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Icon { text: "keyboard"; color: root.accent; font.pixelSize: 26 }
                        ColumnLayout {
                            spacing: 0
                            Label2 { text: "Atajos de teclado"; font.pixelSize: 18; font.bold: true }
                            Label2 {
                                text: "Leídos de ~/.config/niri/config.kdl · Super = tecla Windows · Esc para cerrar"
                                color: root.dim; font.pixelSize: 11
                            }
                        }
                        Item { Layout.fillWidth: true; implicitHeight: 1 }   // empuja el botón a la derecha
                        IconButton { icon: "close"; onClicked: root.shortcutsOpen = false }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.line }

                    // Columnas de grupos (con scroll si no cabe)
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        implicitHeight: cols.implicitHeight
                        contentHeight: cols.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        RowLayout {
                            id: cols
                            width: parent.width
                            spacing: 24

                            Repeater {
                                model: shortcutsWin.columns
                                ColumnLayout {
                                    required property var modelData
                                    Layout.alignment: Qt.AlignTop
                                    Layout.preferredWidth: (cols.width - 48) / 3
                                    spacing: 14

                                    Repeater {
                                        model: modelData
                                        ColumnLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 5
                                            Label2 {
                                                text: modelData.group
                                                color: root.accent; font.bold: true; font.pixelSize: 13
                                            }
                                            Repeater {
                                                model: modelData.items
                                                RowLayout {
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    spacing: 6
                                                    Label2 {
                                                        Layout.fillWidth: true
                                                        text: modelData.desc; font.pixelSize: 12
                                                    }
                                                    // Una o dos combinaciones, cada una como "chip"
                                                    Repeater {
                                                        model: modelData.keys
                                                        Rectangle {
                                                            required property string modelData
                                                            implicitWidth: keyText.implicitWidth + 12
                                                            implicitHeight: 20; radius: 5
                                                            color: "#1fffffff"
                                                            border.color: "#33f2c14e"; border.width: 1
                                                            Text {
                                                                id: keyText
                                                                anchors.centerIn: parent
                                                                text: parent.modelData
                                                                color: root.fg; font.pixelSize: 11; font.family: "monospace"
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------- Tarjeta de una notificación (avisos e historial) ----------
    component NotifCard: Rectangle {
        id: nc
        required property var n
        property bool isPopup: false
        readonly property bool critical: n.urgency === NotificationUrgency.Critical
        readonly property var defaultAction: n.actions.find(a => a.identifier === "default") ?? null
        Layout.fillWidth: true
        implicitHeight: ncRow.implicitHeight + 20
        radius: 12
        color: "#f70b1e3c"   // casi opaco: va encima de las ventanas
        border.color: critical ? root.bad : root.border; border.width: 1

        // Al cerrarse (por la app o por nosotros) quitarlo de los avisos
        Connections { target: nc.n; function onClosed() { root.hidePopup(nc.n); } }
        // Los avisos se ocultan solos (siguen en el historial), salvo los urgentes
        Timer {
            running: nc.isPopup && !nc.critical
            interval: nc.n.expireTimeout > 0 ? nc.n.expireTimeout : 6000
            onTriggered: root.hidePopup(nc.n)
        }
        // Clic en la tarjeta: acción por defecto de la app (p. ej. abrir el chat)
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (nc.defaultAction) nc.defaultAction.invoke();
                root.hidePopup(nc.n);
            }
        }

        RowLayout {
            id: ncRow
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
            spacing: 10

            Item {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 32; implicitHeight: 32
                Image {
                    id: ncImg
                    anchors.fill: parent
                    source: root.notifIcon(nc.n)
                    sourceSize: Qt.size(64, 64)
                    fillMode: Image.PreserveAspectFit
                    visible: status === Image.Ready
                }
                Icon {
                    anchors.centerIn: parent
                    visible: ncImg.status !== Image.Ready
                    text: nc.critical ? "warning" : "notifications"
                    color: nc.critical ? root.bad : root.accent; font.pixelSize: 24
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label2 { text: nc.n.appName || "Notificación"; color: root.dim; font.pixelSize: 10; Layout.fillWidth: true }
                Label2 { text: nc.n.summary; font.bold: true; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2 }
                Label2 {
                    visible: text !== ""
                    text: nc.n.body
                    textFormat: Text.StyledText
                    color: root.dim; font.pixelSize: 12
                    Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 4
                }
                // Botones de acción de la app (menos el "default", que es el clic en la tarjeta)
                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 6
                    visible: children.length > 1
                    Repeater {
                        model: nc.n.actions.filter(a => a.identifier !== "default" && a.text)
                        Rectangle {
                            required property var modelData
                            implicitWidth: actText.implicitWidth + 16; implicitHeight: 24; radius: 12
                            color: actMa.containsMouse ? root.hover : "#1fffffff"
                            border.color: root.border; border.width: 1
                            Text { id: actText; anchors.centerIn: parent; text: parent.modelData.text; color: root.fg; font.pixelSize: 11 }
                            MouseArea { id: actMa; anchors.fill: parent; hoverEnabled: true; onClicked: { parent.modelData.invoke(); root.hidePopup(nc.n); } }
                        }
                    }
                }
            }
            IconButton {
                Layout.alignment: Qt.AlignTop
                size: 22
                icon: "close"
                iconColor: root.dim
                onClicked: nc.n.dismiss()          // la quita también del historial
            }
        }
    }

    // ---------- Avisos emergentes (debajo del widget, por encima de las ventanas) ----------
    PanelWindow {
        visible: root.popups.length > 0 && !root.notifOpen
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-avisos"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; right: true }
        margins { top: 285; right: 20 }
        implicitWidth: 360
        implicitHeight: popupCol.implicitHeight
        color: "transparent"

        ColumnLayout {
            id: popupCol
            width: parent.width
            spacing: 8
            Repeater {
                model: root.popups
                NotifCard { required property var modelData; n: modelData; isPopup: true }
            }
        }
    }

    // ---------- Historial de notificaciones ----------
    PanelWindow {
        visible: root.notifOpen
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-historial"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; right: true }
        margins { top: 285; right: 20 }
        implicitWidth: 380
        implicitHeight: Math.min(620, histCol.implicitHeight + 24)
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: "#f70b1e3c"   // casi opaco: va encima de las ventanas
            border.color: root.border; border.width: 1
            focus: true
            Keys.onEscapePressed: root.notifOpen = false

            ColumnLayout {
                id: histCol
                anchors { fill: parent; margins: 12 }
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Icon { text: "notifications"; color: root.accent }
                    Label2 { text: "Notificaciones"; font.bold: true; font.pixelSize: 15 }
                    Item { Layout.fillWidth: true; implicitHeight: 1 }
                    // No molestar
                    Rectangle {
                        implicitWidth: dndRow.implicitWidth + 14; implicitHeight: 24; radius: 12
                        color: root.dnd ? "#33f2a93b" : (dndMa.containsMouse ? root.hover : "transparent")
                        border.color: root.dnd ? root.accent : root.border; border.width: 1
                        RowLayout {
                            id: dndRow; anchors.centerIn: parent; spacing: 4
                            Icon { text: root.dnd ? "notifications_off" : "do_not_disturb_on"; font.pixelSize: 14; color: root.dnd ? root.accent : root.dim }
                            Text { text: "No molestar"; color: root.dnd ? root.accent : root.dim; font.pixelSize: 11 }
                        }
                        MouseArea { id: dndMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.dnd = !root.dnd }
                    }
                    IconButton { icon: "delete_sweep"; iconColor: root.dim; visible: root.history.length > 0; onClicked: root.clearAll() }
                    IconButton { icon: "close"; iconColor: root.dim; onClicked: root.notifOpen = false }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: root.line }

                Label2 {
                    visible: root.history.length === 0
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 12; Layout.bottomMargin: 12
                    text: "No hay notificaciones"
                    color: root.dim
                }
                Flickable {
                    visible: root.history.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: histList.implicitHeight
                    contentHeight: histList.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: histList
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: root.history
                            NotifCard { required property var modelData; n: modelData }
                        }
                    }
                }
            }
        }
    }
}
