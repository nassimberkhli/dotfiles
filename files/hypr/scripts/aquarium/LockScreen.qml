import QtQuick 2.15
import Quickshell
import Quickshell.Services.UPower

// Écran de verrouillage : même disposition que le thème SDDM, plus l'état du
// PC (batterie, durée du verrouillage, échecs).
Item {
    id: screen
    required property var locker

    readonly property color ink: "#eeeae2"
    readonly property color accent: "#e0b04a"
    readonly property color danger: "#d9695f"
    readonly property string face: "Adwaita Sans"

    property date now: new Date()
    readonly property var jours: ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
    readonly property var mois: ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent
    readonly property real percent: hasBattery ? Math.round(battery.percentage * (battery.percentage <= 1 ? 100 : 1)) : 0
    readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging

    function two(n) { return (n < 10 ? "0" : "") + n }
    function elapsed() {
        var s = Math.max(0, Math.floor((now.getTime() - locker.lockedAt) / 1000))
        var h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return two(h) + ":" + two(m) + ":" + two(s % 60)
    }

    opacity: 0
    Component.onCompleted: { opacity = 1; password.forceActiveFocus() }
    Behavior on opacity { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }

    Timer { interval: 1000; running: true; repeat: true; onTriggered: screen.now = new Date() }

    Connections {
        target: screen.locker
        function onFailed() {
            password.text = ""
            status.text = "mot de passe incorrect"
            status.opacity = 1
            shake.restart()
            password.forceActiveFocus()
        }
    }

    Background {}

    // Pond : ses propres coordonnées, mêmes poissons que le fond d'écran
    Pond {
        anchors.fill: parent
        running: true
        onClicked: password.forceActiveFocus()
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.34
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: screen.two(screen.now.getHours()) + ":" + screen.two(screen.now.getMinutes())
            color: screen.ink
            font.family: screen.face
            font.weight: Font.Light
            font.pixelSize: Math.round(screen.height * 0.13)
            renderType: Text.NativeRendering
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: (screen.jours[screen.now.getDay()] + " " + screen.now.getDate() + " " + screen.mois[screen.now.getMonth()]).toUpperCase()
            color: screen.ink
            opacity: 0.45
            font.family: screen.face
            font.pixelSize: 13
            font.letterSpacing: 3
        }
        Item { width: 1; height: Math.round(screen.height * 0.09) }

        Item {
            id: form
            width: 280
            height: 92
            anchors.horizontalCenter: parent.horizontalCenter

            SequentialAnimation {
                id: shake
                NumberAnimation { target: form; property: "x"; to: form.x + 12; duration: 50 }
                NumberAnimation { target: form; property: "x"; to: form.x - 12; duration: 90 }
                NumberAnimation { target: form; property: "x"; to: form.x + 8; duration: 70 }
                NumberAnimation { target: form; property: "x"; to: form.x; duration: 60 }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Quickshell.env("USER")
                color: screen.ink
                opacity: 0.65
                font.family: screen.face
                font.pixelSize: 15
                font.letterSpacing: 1
            }

            TextInput {
                id: password
                y: 34
                width: parent.width
                height: 32
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                passwordCharacter: "•"
                color: screen.ink
                font.family: screen.face
                font.pixelSize: 20
                font.letterSpacing: 5
                cursorVisible: false
                cursorDelegate: Item {}
                enabled: !screen.locker.busy
                clip: true

                onTextEdited: {
                    status.opacity = 0
                    Sim.ripple(Math.random() * screen.width, Math.random() * screen.height, 38 + Math.random() * 40, 0.22)
                }
                onAccepted: screen.locker.submit(text)
                Keys.onEscapePressed: text = ""

                Text {
                    anchors.centerIn: parent
                    visible: password.text.length === 0
                    text: "mot de passe"
                    color: screen.ink
                    opacity: 0.28
                    font.family: screen.face
                    font.pixelSize: 13
                    font.letterSpacing: 3
                }
            }

            Rectangle {
                y: 70
                height: 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: screen.locker.busy ? parent.width : password.text.length > 0 ? parent.width * 0.9 : parent.width * 0.6
                color: password.text.length > 0 || screen.locker.busy ? screen.accent : screen.ink
                opacity: screen.locker.busy ? 0.9 : password.text.length > 0 ? 0.85 : 0.25
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
        }

        Text {
            id: status
            anchors.horizontalCenter: parent.horizontalCenter
            height: 24
            color: screen.danger
            font.family: screen.face
            font.pixelSize: 12
            font.letterSpacing: 2
            opacity: 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
    }

    // ---- bas : durée du verrouillage · batterie · échecs ----
    Column {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 34
        spacing: 4
        Text {
            text: "VERROUILLÉ DEPUIS"
            color: screen.ink; opacity: 0.35
            font.family: screen.face; font.pixelSize: 10; font.letterSpacing: 3
        }
        Text {
            text: screen.elapsed()
            color: screen.ink; opacity: 0.7
            font.family: screen.face; font.pixelSize: 16; font.letterSpacing: 2
        }
    }

    Column {
        visible: screen.hasBattery
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 34
        spacing: 6
        Text {
            anchors.right: parent.right
            text: screen.percent + " %" + (screen.charging ? "  ·  EN CHARGE" : "")
            color: screen.percent <= 20 && !screen.charging ? screen.danger : screen.ink
            opacity: 0.75
            font.family: screen.face; font.pixelSize: 16; font.letterSpacing: 2
        }
        Rectangle {
            anchors.right: parent.right
            width: 120; height: 2
            color: Qt.alpha(screen.ink, 0.15)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(100, screen.percent)) / 100
                height: parent.height
                color: screen.charging ? screen.accent : (screen.percent <= 20 ? screen.danger : screen.ink)
                opacity: 0.85
            }
        }
    }

    Text {
        visible: screen.locker.failures > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 34
        text: screen.locker.failures + (screen.locker.failures > 1 ? " ÉCHECS" : " ÉCHEC")
        color: screen.danger; opacity: 0.8
        font.family: screen.face; font.pixelSize: 11; font.letterSpacing: 3
    }
}
