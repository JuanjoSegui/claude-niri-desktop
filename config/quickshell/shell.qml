// Desktop for niri: wallpaper, widget (clock, calendar, battery, volume, brightness,
// Wi-Fi, Bluetooth, media, power), notifications and a keyboard shortcuts panel.
// Hot reload: Quickshell reloads by itself when you save this file.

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

    // ---------- Wallpaper ----------
    // Put your image as wallpaper.png next to this file (~/.config/quickshell/)
    readonly property string wallpaper: "file://" + Quickshell.shellDir + "/wallpaper.png"

    // ---------- Theme (colors taken from the RPG wallpaper) ----------
    // Navy panels matching the sky; golden accent like the sword and the hair.
    // (the outer container is fully transparent; only the cards have a background)
    readonly property color card:    "#a60b1e3c"   // cards: night blue at 65 %
    readonly property color border:  "#59f2c14e"   // subtle golden border
    readonly property color line:    "#26ffffff"   // separators and slider tracks
    readonly property color hover:   "#33f2c14e"   // button background on hover
    readonly property color fg:      "#fdf6e3"     // cream text (clouds)
    readonly property color dim:     "#a9bddb"     // secondary text, light blue
    readonly property color faint:   "#5ca9bddb"   // days from other months
    readonly property color accent:  "#f2a93b"     // orange gold
    readonly property color accentText: "#0b1e3c"     // text on the accent
    readonly property color good:    "#9ad36a"     // hill green
    readonly property color warn:    "#f2c14e"     // gold
    readonly property color bad:     "#ff6b5b"     // cape red
    readonly property string iconFont: "Material Icons"
    readonly property var loc: Qt.locale("en_US")

    // ---------- Data sources ----------
    SystemClock { id: clock; precision: SystemClock.Seconds }

    // Volume (PipeWire): the node must be "tracked" for its properties to be live
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    // Battery (UPower)
    readonly property var bat: UPower.displayDevice

    // Media (MPRIS): the first player that is playing, or the first one there is
    readonly property var player: {
        const ps = Mpris.players.values;
        return ps.find(p => p.isPlaying) ?? ps[0] ?? null;
    }

    // Bluetooth (BlueZ)
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btDevices: Bluetooth.devices.values.filter(d => d.paired || d.connected)

    // Wi-Fi: read with `iw` every 10 s (works without NetworkManager)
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

    // Brightness: read and set with brightnessctl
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
    // State: "Running", "Stopped", "NeedsLogin", "" (not installed / no service)
    property string tsState: ""
    property int tsPeers: 0            // other devices online right now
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
    // Turn on / off (your user is a Tailscale "operator": no sudo needed)
    Process {
        id: tsToggle
        onExited: { root.tsBusy = false; tsProc.running = true; }
    }
    function toggleTailscale() {
        if (root.tsState === "NeedsLogin" || root.tsState === "") {
            // Login needed: open a terminal with the Tailscale link
            Quickshell.execDetached(["alacritty", "--class", "tailscale", "-e", "sh", "-c",
                "tailscale up --operator=$USER; echo; read -p 'Press Enter to close' x"]);
            return;
        }
        root.tsBusy = true;
        tsToggle.command = root.tsState === "Running" ? ["tailscale", "down"] : ["tailscale", "up"];
        tsToggle.running = true;
    }

    // Keyboard shortcuts: read from ~/.config/niri/config.kdl every time the panel opens
    property bool shortcutsOpen: false
    property var shortcuts: []
    Process {
        id: shortcutsProc
        command: ["python3", "-I", Quickshell.shellDir + "/scripts/niri-binds.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.shortcuts = JSON.parse(text); }
                catch (e) { root.shortcuts = [{ group: "Error", items: [{ keys: [], desc: "Could not read the shortcuts" }] }]; }
            }
        }
    }
    function toggleShortcuts() {
        if (!shortcutsOpen) shortcutsProc.running = true;
        shortcutsOpen = !shortcutsOpen;
    }
    // Also from a terminal or a keybind: qs ipc call shortcuts toggle
    IpcHandler {
        target: "shortcuts"
        function toggle(): void { root.toggleShortcuts(); }
    }

    // ---------- Notifications (Quickshell acts as the notification server) ----------
    property bool dnd: false              // do not disturb: stored but not shown
    property bool notifOpen: false        // history panel open
    property var popups: []               // notifications currently shown as popups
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
            n.tracked = true;                           // keep it in the history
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
        target: "notifications"
        function toggle(): void { root.notifOpen = !root.notifOpen; }
        function dnd(): void { root.dnd = !root.dnd; }
        function clear(): void { root.clearAll(); }
    }

    // ---------- Lock screen (LockScreen.qml) ----------
    LockScreen {
        id: lockScreen
        theme: root
        wallpaper: root.wallpaper
        clockDate: clock.date
    }

    // ---------- Power ----------
    property string powerConfirm: ""      // action waiting for confirmation ("reboot" / "poweroff")
    Timer { id: confirmTimer; interval: 3000; onTriggered: root.powerConfirm = "" }
    function power(action) {
        if (action === "lock") {
            lockScreen.lockNow();
        } else if (action === "suspend") {
            Quickshell.execDetached(["systemctl", "suspend"]);       // swayidle locks before sleeping
        } else if (root.powerConfirm === action) {                   // second click: confirm
            root.powerConfirm = "";
            Quickshell.execDetached(["systemctl", action]);
        } else {
            root.powerConfirm = action;                              // first click: ask for confirmation
            confirmTimer.restart();
        }
    }

    // ---------- Helpers ----------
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
        if (!bat || !bat.isPresent) return "No battery";
        switch (bat.state) {
        // Short texts: they share the row with the Wi-Fi and Bluetooth icons
        case UPowerDeviceState.Charging:     return bat.timeToFull > 0 ? "⚡ " + fmtTime(bat.timeToFull) : "Charging";
        case UPowerDeviceState.FullyCharged: return "Full";
        case UPowerDeviceState.Discharging:  return bat.timeToEmpty > 0 ? fmtTime(bat.timeToEmpty) : "On battery";
        case UPowerDeviceState.PendingCharge: return "Not charging";
        default: return "Plugged in";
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


    // ---------- Reusable components ----------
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
    // Fixed-width card; all of them take the row height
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

    // ---------- Wallpaper ("background" layer, one per monitor) ----------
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
                // Loaded at the monitor resolution, not 4K, to save memory
                sourceSize: Qt.size(modelData.width, modelData.height)
                asynchronous: true
                smooth: true
            }
        }
    }

    // ---------- Widget window: horizontal row at the top right (in the sky) ----------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Bottom          // on the desktop, behind the windows
            WlrLayershell.namespace: "quickshell-widget"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore           // doesn't reserve space from windows

            anchors { top: true; right: true }
            margins { top: 20; right: 20 }
            implicitWidth: row.implicitWidth
            implicitHeight: row.implicitHeight
            color: "transparent"                          // fully transparent outside

            RowLayout {
                id: row
                anchors.fill: parent
                spacing: 10

                // ---- Time and date ----
                Card {
                    w: 180
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatTime(clock.date, "HH:mm")
                        color: root.fg; font.pixelSize: 46; font.weight: Font.Light
                    }
                    Label2 {
                        Layout.alignment: Qt.AlignHCenter
                        readonly property string raw: root.loc.toString(clock.date, "dddd")
                        text: raw.charAt(0).toUpperCase() + raw.slice(1)
                        font.bold: true
                    }
                    Label2 {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.loc.toString(clock.date, "MMMM d, yyyy")
                        color: root.dim; font.pixelSize: 12
                    }
                    // Button: opens the keyboard shortcuts panel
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
                            Label2 { text: "Shortcuts"; font.pixelSize: 12 }
                        }
                        MouseArea { id: kbMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.toggleShortcuts() }
                    }
                    // Power: lock, suspend, reboot and power off (the last two need a second click)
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
                        text: "Click again to " + (root.powerConfirm === "reboot" ? "reboot" : "power off")
                        color: root.bad; font.pixelSize: 10
                    }
                }

                // ---- Calendar ----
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
                            text: root.loc.standaloneMonthName(cal.month) + " " + cal.year
                            font.capitalization: Font.Capitalize; font.bold: true; font.pixelSize: 12
                            MouseArea {   // click on the month: back to today
                                anchors.fill: parent
                                onClicked: { cal.month = clock.date.getMonth(); cal.year = clock.date.getFullYear(); }
                            }
                        }
                        IconButton { icon: "chevron_right"; size: 22; onClicked: cal.shift(1) }
                    }
                    // Own grid: Monday-to-Sunday weeks, 6 rows x 7 columns
                    GridLayout {
                        id: grid
                        Layout.fillWidth: true
                        columns: 7; rowSpacing: 1; columnSpacing: 1
                        // Cell width from the card's fixed width
                        readonly property real cell: Math.floor((cal.w - 20 - 6 * columnSpacing) / 7)
                        Repeater {
                            model: ["M", "T", "W", "T", "F", "S", "S"]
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
                                const offset = (first.getDay() + 6) % 7;   // Monday = 0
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

                // ---- Battery, volume and brightness ----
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

                        // Wi-Fi: click opens nmtui (needs NetworkManager) to pick a network
                        IconButton {
                            size: 30
                            icon: root.wifiIcon()
                            iconColor: root.wifiSsid ? root.accent : root.dim
                            onClicked: Quickshell.execDetached(["alacritty", "--class", "nmtui", "-e", "nmtui", "connect"])
                        }
                        // Bluetooth: click opens Blueman; right click turns the adapter on/off.
                        // The green dot means a device is connected.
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
                        // Tailscale: click turns it on/off; right click shows your devices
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
                                    "tailscale status; echo; read -p 'Press Enter to close' x"])
                            }
                            Rectangle {   // green dot: other devices are online
                                visible: root.tsState === "Running" && root.tsPeers > 0
                                width: 7; height: 7; radius: 3.5; color: root.good
                                anchors { right: parent.right; bottom: parent.bottom; margins: 3 }
                            }
                        }
                        // Notifications: click opens the history; right click toggles "do not disturb"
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
                            Rectangle {   // counter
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
                            // Click: audio mixer (pavucontrol). Right click: mute.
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

                // ---- Media (only when something is playing) ----
                Card {
                    w: 190
                    visible: root.player !== null
                    Icon { text: "music_note"; color: root.accent; Layout.alignment: Qt.AlignHCenter }
                    Label2 { text: root.player?.trackTitle || "Untitled"; font.bold: true; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter }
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

    // ---------- Keyboard shortcuts panel ("overlay" layer, on top of everything) ----------
    PanelWindow {
        id: shortcutsWin
        visible: root.shortcutsOpen
        screen: Quickshell.screens[0]

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-shortcuts"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // so Esc can close it
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#99050d1c"                                         // dims the desktop

        // Spreads the groups over 3 columns balanced by number of rows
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

            // Click outside the panel: close
            MouseArea { anchors.fill: parent; onClicked: root.shortcutsOpen = false }

            Rectangle {
                id: sheet
                anchors.centerIn: parent
                width: Math.min(parent.width - 80, 1180)
                height: Math.min(parent.height - 80, content.implicitHeight + 40)
                radius: 18
                color: "#f00b1e3c"
                border.color: root.border; border.width: 1

                MouseArea { anchors.fill: parent }   // clicks inside don't close it

                ColumnLayout {
                    id: content
                    anchors { fill: parent; margins: 20 }
                    spacing: 14

                    // Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Icon { text: "keyboard"; color: root.accent; font.pixelSize: 26 }
                        ColumnLayout {
                            spacing: 0
                            Label2 { text: "Keyboard shortcuts"; font.pixelSize: 18; font.bold: true }
                            Label2 {
                                text: "Read from ~/.config/niri/config.kdl · Super = Windows key · Esc to close"
                                color: root.dim; font.pixelSize: 11
                            }
                        }
                        Item { Layout.fillWidth: true; implicitHeight: 1 }   // pushes the button to the right
                        IconButton { icon: "close"; onClicked: root.shortcutsOpen = false }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: root.line }

                    // Group columns (scrollable if they don't fit)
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
                                                    // One or two key combos, each one as a "chip"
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

    // ---------- Notification card (popups and history) ----------
    component NotifCard: Rectangle {
        id: nc
        required property var n
        property bool isPopup: false
        readonly property bool critical: n.urgency === NotificationUrgency.Critical
        readonly property var defaultAction: n.actions.find(a => a.identifier === "default") ?? null
        Layout.fillWidth: true
        implicitHeight: ncRow.implicitHeight + 20
        radius: 12
        color: "#f70b1e3c"   // almost opaque: it goes over the windows
        border.color: critical ? root.bad : root.border; border.width: 1

        // When it closes (by the app or by us), remove it from the popups
        Connections { target: nc.n; function onClosed() { root.hidePopup(nc.n); } }
        // Popups hide by themselves (they stay in the history), except critical ones
        Timer {
            running: nc.isPopup && !nc.critical
            interval: nc.n.expireTimeout > 0 ? nc.n.expireTimeout : 6000
            onTriggered: root.hidePopup(nc.n)
        }
        // Click on the card: the app's default action (e.g. open the chat)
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
                Label2 { text: nc.n.appName || "Notification"; color: root.dim; font.pixelSize: 10; Layout.fillWidth: true }
                Label2 { text: nc.n.summary; font.bold: true; Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 2 }
                Label2 {
                    visible: text !== ""
                    text: nc.n.body
                    textFormat: Text.StyledText
                    color: root.dim; font.pixelSize: 12
                    Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 4
                }
                // App action buttons (except "default", which is the click on the card)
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
                onClicked: nc.n.dismiss()          // also removes it from the history
            }
        }
    }

    // ---------- Popups (below the widget, above the windows) ----------
    PanelWindow {
        visible: root.popups.length > 0 && !root.notifOpen
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-popups"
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

    // ---------- Notification history ----------
    PanelWindow {
        visible: root.notifOpen
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-history"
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
            color: "#f70b1e3c"   // almost opaque: it goes over the windows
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
                    Label2 { text: "Notifications"; font.bold: true; font.pixelSize: 15 }
                    Item { Layout.fillWidth: true; implicitHeight: 1 }
                    // Do not disturb
                    Rectangle {
                        implicitWidth: dndRow.implicitWidth + 14; implicitHeight: 24; radius: 12
                        color: root.dnd ? "#33f2a93b" : (dndMa.containsMouse ? root.hover : "transparent")
                        border.color: root.dnd ? root.accent : root.border; border.width: 1
                        RowLayout {
                            id: dndRow; anchors.centerIn: parent; spacing: 4
                            Icon { text: root.dnd ? "notifications_off" : "do_not_disturb_on"; font.pixelSize: 14; color: root.dnd ? root.accent : root.dim }
                            Text { text: "Do not disturb"; color: root.dnd ? root.accent : root.dim; font.pixelSize: 11 }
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
                    text: "No notifications"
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
