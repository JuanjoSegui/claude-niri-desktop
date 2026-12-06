// Lock screen (replaces swaylock).
// - ext-session-lock protocol: if Quickshell crashed, niri keeps the screen locked
//   (red), never unlocked.
// - The password is checked with PAM using /etc/pam.d/swaylock ("auth include login"),
//   i.e. the same password you log in with.
// - It locks from: the 🔒 button in the widget, closing the lid (swayidle) or
//   `qs ipc call lock lock`.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

Scope {
    id: bl

    // Theme and wallpaper: passed from shell.qml
    required property var theme
    required property string wallpaper
    required property var clockDate

    property bool locked: false
    property bool busy: false          // checking the password
    property string error: ""
    property string pending: ""        // typed password, until PAM asks for it
    readonly property string user: Quickshell.env("USER")

    function lockNow() {
        error = "";
        locked = true;
    }
    function submit(password) {
        if (busy) return;
        if (password === "") {           // e.g. the key you pressed to wake the laptop
            error = "";
            return;
        }
        pending = password;
        error = "";
        busy = true;
        if (!pam.start()) {
            busy = false;
            error = "Could not start the check";
        }
    }

    PamContext {
        id: pam
        config: "swaylock"
        onPamMessage: {
            if (responseRequired) {
                respond(bl.pending);
                bl.pending = "";
            }
        }
        onCompleted: result => {
            bl.busy = false;
            bl.pending = "";
            if (result === PamResult.Success) {
                bl.locked = false;
                bl.error = "";
            } else {
                bl.error = "Wrong password, try again";
            }
        }
        onError: err => {
            bl.busy = false;
            bl.pending = "";
            bl.error = "Error while checking the password";
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { bl.lockNow(); }
        function isLocked(): bool { return bl.locked; }
    }

    WlSessionLock {
        id: sessionLock
        locked: bl.locked

        WlSessionLockSurface {
            id: surface
            color: "#0b1e3c"

            // Background: the desktop wallpaper, dimmed
            Image {
                anchors.fill: parent
                source: bl.wallpaper
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(surface.width, surface.height)
                asynchronous: true
            }
            Rectangle { anchors.fill: parent; color: "#990b1e3c" }

            // Time at the top
            ColumnLayout {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: parent.height * 0.12 }
                spacing: 0
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatTime(bl.clockDate, "HH:mm")
                    color: bl.theme.fg; font.pixelSize: 96; font.weight: Font.Light
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    readonly property string raw: bl.theme.loc.toString(bl.clockDate, "dddd, MMMM d")
                    text: raw.charAt(0).toUpperCase() + raw.slice(1)
                    color: bl.theme.dim; font.pixelSize: 20
                }
            }

            // Center card with user and password
            Rectangle {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: parent.height * 0.08
                width: 360
                height: card.implicitHeight + 48
                radius: 20
                color: "#d90b1e3c"
                border.color: bl.theme.border; border.width: 1

                ColumnLayout {
                    id: card
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 24 }
                    spacing: 14

                    // Avatar with the initial
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 72; height: 72; radius: 36
                        color: bl.theme.accent
                        Text {
                            anchors.centerIn: parent
                            text: bl.user.charAt(0).toUpperCase()
                            color: bl.theme.accentText; font.pixelSize: 34; font.bold: true
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: bl.user
                        color: bl.theme.fg; font.pixelSize: 18; font.bold: true
                    }

                    // Password field
                    TextField {
                        id: field
                        Layout.fillWidth: true
                        implicitHeight: 44
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        placeholderText: bl.busy ? "Checking…" : "Password"
                        placeholderTextColor: bl.theme.dim
                        enabled: !bl.busy
                        color: bl.theme.fg
                        font.pixelSize: 16
                        horizontalAlignment: TextInput.AlignHCenter
                        focus: true
                        background: Rectangle {
                            radius: 22
                            color: "#26ffffff"
                            border.width: field.activeFocus ? 2 : 1
                            border.color: bl.error !== "" ? bl.theme.bad
                                        : field.activeFocus ? bl.theme.accent : bl.theme.border
                        }
                        onAccepted: {
                            const pw = text;
                            text = "";
                            bl.submit(pw);
                        }
                        // Always refocus (when shown, after an error, on wake)
                        Component.onCompleted: forceActiveFocus()
                        onEnabledChanged: if (enabled) forceActiveFocus()
                        Connections {
                            target: bl
                            function onLockedChanged() { if (bl.locked) { field.text = ""; field.forceActiveFocus(); } }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: bl.error !== "" ? bl.error
                            : bl.busy ? "Checking…"
                            : "Type your password and press Enter"
                        color: bl.error !== "" ? bl.theme.bad : bl.theme.dim
                        font.pixelSize: 12
                    }
                }
            }

            // A click anywhere gives focus back to the field
            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: field.forceActiveFocus()
            }
        }
    }
}
