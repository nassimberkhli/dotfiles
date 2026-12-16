import QtQuick 2.15

// Écran de connexion « Koï » : un bassin sombre, des carpes qui suivent le
// curseur, un clic jette une pastille de nourriture. Interface réduite à
// l'heure, au mot de passe et à trois actions système.
Rectangle {
    id: root
    width: 1280
    height: 720
    color: cfg("backgroundColor", "#0a0a0b")

    function cfg(key, fallback) { return config.stringValue(key) || fallback }

    readonly property color ink: cfg("textColor", "#eeeae2")
    readonly property color accent: cfg("accentColor", "#e0b04a")
    readonly property color danger: cfg("errorColor", "#d9695f")
    readonly property string face: cfg("font", "Adwaita Sans")

    readonly property int usernameRole: Qt.UserRole + 1
    readonly property int sessionNameRole: Qt.UserRole + 4
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property bool busy: false

    readonly property string userName: userModel.data(userModel.index(userIndex, 0), usernameRole) || ""
    readonly property string sessionName: sessionModel.data(sessionModel.index(sessionIndex, 0), sessionNameRole) || ""

    property date now: new Date()
    readonly property var jours: ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
    readonly property var mois: ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]

    function two(n) { return (n < 10 ? "0" : "") + n }

    opacity: 0
    Component.onCompleted: { opacity = 1; password.forceActiveFocus() }
    Behavior on opacity { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }

    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            password.text = ""
            status.text = "mot de passe incorrect"
            status.opacity = 1
            shake.restart()
            password.forceActiveFocus()
        }
        function onLoginSucceeded() { status.text = ""; root.busy = true }
    }

    // ------------------------------------------------------------ bassin
    // Même bassin que le fond d'écran de la session et l'écran de verrouillage.
    Background {}
    Pond { anchors.fill: parent; onClicked: password.forceActiveFocus() }

    // ------------------------------------------------------------ centre
    Column {
        id: center
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.34
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.two(root.now.getHours()) + ":" + root.two(root.now.getMinutes())
            color: root.ink
            font.family: root.face
            font.weight: Font.Light
            font.pixelSize: Math.round(root.height * 0.13)
            renderType: Text.NativeRendering
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: (root.jours[root.now.getDay()] + " " + root.now.getDate() + " " + root.mois[root.now.getMonth()]).toUpperCase()
            color: root.ink
            opacity: 0.45
            font.family: root.face
            font.pixelSize: 13
            font.letterSpacing: 3
        }
        Item { width: 1; height: Math.round(root.height * 0.09) }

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
                id: who
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.userName
                color: root.ink
                opacity: whoArea.containsMouse ? 0.95 : 0.65
                font.family: root.face
                font.pixelSize: 15
                font.letterSpacing: 1
                Behavior on opacity { NumberAnimation { duration: 150 } }
                MouseArea {
                    id: whoArea
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    onClicked: if (userModel.count > 1) { root.userIndex = (root.userIndex + 1) % userModel.count; password.forceActiveFocus() }
                }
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
                color: root.ink
                font.family: root.face
                font.pixelSize: 20
                font.letterSpacing: 5
                cursorVisible: false
                cursorDelegate: Item {}
                enabled: !root.busy
                clip: true

                onTextEdited: {
                    status.opacity = 0
                    var p = form.mapToItem(root, form.width / 2, 70)
                    Sim.ripple(p.x, p.y, 38, 0.22)
                }
                onAccepted: {
                    if (text.length === 0) return
                    root.busy = true
                    status.text = ""
                    sddm.login(root.userName, text, root.sessionIndex)
                }
                Keys.onEscapePressed: text = ""

                Text {
                    anchors.centerIn: parent
                    visible: password.text.length === 0
                    text: "mot de passe"
                    color: root.ink
                    opacity: 0.28
                    font.family: root.face
                    font.pixelSize: 13
                    font.letterSpacing: 3
                }
            }

            Rectangle {
                id: line
                y: 70
                height: 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.busy ? parent.width : password.text.length > 0 ? parent.width * 0.9 : parent.width * 0.6
                color: password.text.length > 0 || root.busy ? root.accent : root.ink
                opacity: root.busy ? 0.9 : password.text.length > 0 ? 0.85 : 0.25
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                SequentialAnimation on opacity {
                    running: root.busy
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 600 }
                    NumberAnimation { to: 0.95; duration: 600 }
                }
            }
        }

        Text {
            id: status
            anchors.horizontalCenter: parent.horizontalCenter
            height: 24
            color: root.danger
            font.family: root.face
            font.pixelSize: 12
            font.letterSpacing: 2
            opacity: 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
    }

    // ------------------------------------------------------------ bas
    Text {
        id: capsHint
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 34
        visible: typeof keyboard !== "undefined" && keyboard.capsLock
        text: "MAJUSCULES ACTIVÉES"
        color: root.accent
        font.family: root.face
        font.pixelSize: 11
        font.letterSpacing: 3
    }

    Text {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 34
        text: root.sessionName.toLowerCase()
        color: root.ink
        opacity: sessionArea.containsMouse ? 0.9 : 0.4
        font.family: root.face
        font.pixelSize: 12
        font.letterSpacing: 2
        Behavior on opacity { NumberAnimation { duration: 150 } }
        MouseArea {
            id: sessionArea
            anchors.fill: parent
            anchors.margins: -8
            hoverEnabled: true
            onClicked: { root.sessionIndex = (root.sessionIndex + 1) % Math.max(1, sessionModel.rowCount()); password.forceActiveFocus() }
        }
    }

    // F1 : utilisateur suivant · F2 : redémarrer · F3 : éteindre (second appui pour confirmer)
    property string armed: ""

    function notice(text, color) {
        status.text = text
        status.color = color
        status.opacity = 1
        noticeTimer.restart()
    }
    function nextUser() {
        if (userModel.count > 1) {
            userIndex = (userIndex + 1) % userModel.count
            notice("utilisateur : " + userName, accent)
        } else notice("un seul utilisateur", accent)
        password.forceActiveFocus()
    }
    function powerAction(kind) {
        if (armed === kind) {
            armed = ""
            if (kind === "reboot" && sddm.canReboot) sddm.reboot()
            else if (kind === "poweroff" && sddm.canPowerOff) sddm.powerOff()
            return
        }
        armed = kind
        notice(kind === "reboot" ? "appuyez encore sur F2 pour redémarrer" : "appuyez encore sur F3 pour éteindre", danger)
        armTimer.restart()
    }

    Timer { id: noticeTimer; interval: 3000; onTriggered: status.opacity = 0 }
    Timer { id: armTimer; interval: 3000; onTriggered: root.armed = "" }

    focus: true
    Keys.onPressed: function (e) {
        if (e.key === Qt.Key_F1) { nextUser(); e.accepted = true }
        else if (e.key === Qt.Key_F2) { powerAction("reboot"); e.accepted = true }
        else if (e.key === Qt.Key_F3) { powerAction("poweroff"); e.accepted = true }
    }

    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 34
        spacing: 28

        Repeater {
            model: [
                { key: "F1", label: "utilisateur", ok: true, run: function () { root.nextUser() } },
                { key: "F2", label: "redémarrer", ok: true, run: function () { root.powerAction("reboot") } },
                { key: "F3", label: "éteindre", ok: true, run: function () { root.powerAction("poweroff") } }
            ]
            delegate: Item {
                width: hint.width
                height: hint.height
                opacity: area.containsMouse ? 0.95 : 0.45
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Row {
                    id: hint
                    spacing: 8
                    Text {
                        text: modelData.key
                        color: root.accent
                        font.family: root.face; font.pixelSize: 11; font.letterSpacing: 1
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: modelData.label
                        color: root.ink
                        font.family: root.face; font.pixelSize: 12; font.letterSpacing: 2
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    onClicked: modelData.run()
                }
            }
        }
    }
}
