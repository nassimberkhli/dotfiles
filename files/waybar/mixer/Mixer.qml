pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: mixer
    property color ink: "#eeeae2"
    property color accent: "#e0b04a"
    property color secondary: "#7692ac"
    property color background: "#0a0a0b"
    property var sink
    property var source
    property var streams: []
    property var devices: ({})
    property string expanded: ""
    property int maxHeight: 720
    property real grow: 1
    property real neck: 1
    property bool dragging: false
    signal command(string key)

    // Le panneau est suspendu à la barre : mêmes teinte et filet, raccords concaves en haut.
    readonly property real flare: 14
    readonly property real corner: 14
    implicitWidth: 322 + 2 * flare
    implicitHeight: Math.min(maxHeight, body.height + 26)
    color: "transparent"

    Dock {
        anchors.fill: parent
        ink: mixer.ink
        background: mixer.background
        grow: mixer.grow
        neck: mixer.neck
    }

    function reset() {
        expanded = ""
        scroll.contentY = 0
    }

    function appName(node) {
        const props = node?.properties || {}
        return props["application.name"] || node?.description || node?.name || "Application"
    }

    function appIcon(node) {
        const name = appName(node).toLowerCase()
        if (name.includes("firefox")) return ""
        if (name.includes("discord")) return ""
        if (name.includes("spotify")) return ""
        if (name.includes("chrom")) return ""
        if (name.includes("mpd")) return "󰝚"
        return "󰎈"
    }

    component Caption: Text {
        color: mixer.ink
        font.family: "Adwaita Sans"
        font.pixelSize: 13
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }
    component Glyph: Caption {
        font.family: "Symbols Nerd Font"
        font.pixelSize: 16
        horizontalAlignment: Text.AlignHCenter
    }
    component Rule: Rectangle {
        width: parent.width - 12
        x: 6
        height: 1
        color: Qt.alpha(mixer.ink, 0.10)
    }
    component TapRow: Rectangle {
        property alias hit: area
        width: parent.width
        height: 32
        radius: 8
        color: area.containsMouse ? Qt.alpha(mixer.ink, 0.07) : "transparent"
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
        }
    }

    component DevicePicker: Column {
        id: picker
        required property string group
        required property var node
        required property var choices
        readonly property bool output: group === "output"
        readonly property bool open: mixer.expanded === group
        readonly property var current: choices.find(d => d.active && d.name === node?.name)
        width: parent.width
        TapRow {
            hit.onClicked: mixer.expanded = picker.open ? "" : picker.group
            Glyph {
                width: 30
                height: parent.height
                color: mixer.accent
                text: !picker.output ? "󰍬" : picker.current?.headset ? "󰋋" : "󰓃"
            }
            Caption {
                x: 36
                height: parent.height
                width: parent.width - 65
                font.weight: Font.DemiBold
                text: picker.current?.label || picker.node?.description
                    || (picker.output ? "Aucune sortie" : "Aucun microphone")
            }
            Glyph {
                anchors.right: parent.right
                width: 26
                height: parent.height
                text: picker.open ? "󰅃" : "󰅀"
                visible: picker.choices.length > 0
                opacity: 0.6
            }
        }
        Repeater {
            model: picker.open ? picker.choices : []
            delegate: TapRow {
                id: choice
                required property var modelData
                hit.onClicked: {
                    mixer.command(modelData.key)
                    mixer.expanded = ""
                }
                Glyph {
                    width: 30
                    height: parent.height
                    text: "󰄬"
                    color: mixer.accent
                    visible: picker.current?.key === choice.modelData.key
                }
                Caption {
                    x: 36
                    width: parent.width - 45
                    height: parent.height
                    text: choice.modelData.label
                    opacity: 0.8
                    font.pixelSize: 12
                }
            }
        }
    }

    component Level: Item {
        id: row
        required property var node
        required property string title
        required property string glyph
        property bool main: false
        readonly property var audio: node?.audio ?? null
        readonly property bool muted: audio?.muted ?? false
        width: parent.width
        height: 49
        visible: !!audio
        TapRow {
            width: 30
            height: 32
            y: 7
            hit.onClicked: if (row.audio) row.audio.muted = !row.muted
            Glyph {
                anchors.fill: parent
                text: row.muted ? (row.node === mixer.source ? "󰍭" : "󰖁") : row.glyph
                color: row.muted ? mixer.accent : mixer.ink
                opacity: row.muted || parent.hit.containsMouse ? 1 : 0.75
            }
        }
        Caption {
            x: 36
            y: 4
            width: parent.width - 92
            height: 19
            text: row.title
            opacity: row.muted ? 0.5 : 0.94
            font.weight: row.main ? Font.DemiBold : Font.Medium
        }
        Caption {
            anchors.right: parent.right
            anchors.rightMargin: 6
            horizontalAlignment: Text.AlignRight
            y: 4
            height: 19
            font.pixelSize: 12
            opacity: row.muted ? 0.55 : 0.75
            text: row.muted ? "Muet" : Math.round((slider.pressed ? slider.value : row.audio?.volume ?? 0) * 100) + " %"
        }
        Slider {
            id: slider
            x: 36
            y: 22
            width: parent.width - 42
            height: 21
            padding: 0
            hoverEnabled: true
            stepSize: 0.01
            value: Math.min(1, row.audio?.volume ?? 0)
            onMoved: if (row.audio) row.audio.volume = value
            onPressedChanged: mixer.dragging = pressed
            Component.onDestruction: if (pressed) mixer.dragging = false
            background: Rectangle {
                x: slider.leftPadding
                y: (slider.height - height) / 2
                width: slider.availableWidth
                height: 4
                radius: 2
                color: Qt.alpha(mixer.ink, 0.14)
                Rectangle {
                    height: parent.height
                    width: parent.width * slider.visualPosition
                    radius: 2
                    color: row.muted ? Qt.alpha(mixer.ink, 0.28) : row.main ? mixer.accent : mixer.secondary
                }
            }
            handle: Rectangle {
                x: slider.visualPosition * (slider.availableWidth - width)
                y: (slider.height - height) / 2
                width: slider.hovered || slider.pressed ? 13 : 10
                height: width
                radius: width / 2
                color: mixer.ink
                opacity: row.muted ? 0.45 : 1
                Behavior on width { NumberAnimation { duration: 90 } }
            }
        }
    }

    component Option: TapRow {
        id: option
        required property string title
        required property string key
        readonly property bool checked: !!mixer.devices[key]
        enabled: !mixer.devices.error && mixer.devices[key] !== undefined
        opacity: enabled ? 1 : 0.5
        hit.onClicked: mixer.command(key)
        Caption {
            x: 6
            height: parent.height
            width: parent.width - 56
            text: option.title
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 18
            radius: 9
            color: option.checked ? mixer.accent : Qt.alpha(mixer.ink, 0.18)
            Rectangle {
                y: 3
                x: option.checked ? 17 : 3
                width: 12
                height: 12
                radius: 6
                color: option.checked ? mixer.background : mixer.ink
                Behavior on x { NumberAnimation { duration: 130 } }
            }
        }
    }

    Flickable {
        id: scroll
        anchors.fill: parent
        anchors.topMargin: 13
        anchors.bottomMargin: 13
        anchors.leftMargin: 13 + mixer.flare
        anchors.rightMargin: 13 + mixer.flare
        clip: true
        contentHeight: body.height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { width: 4; policy: ScrollBar.AsNeeded }
        Column {
            id: body
            width: scroll.width
            spacing: 4
            DevicePicker {
                group: "output"
                node: mixer.sink
                choices: mixer.devices.outputs || []
            }
            Level { node: mixer.sink; title: "Général"; glyph: "󰕾"; main: true }
            Rule {}
            Repeater {
                model: mixer.streams
                delegate: Level {
                    required property var modelData
                    node: modelData
                    title: mixer.appName(node)
                    glyph: mixer.appIcon(node)
                }
            }
            Caption {
                x: 6
                height: 34
                visible: !mixer.streams.length
                text: "Aucune application en lecture"
                font.pixelSize: 12
                opacity: 0.55
            }
            Rule {}
            DevicePicker {
                group: "input"
                node: mixer.source
                choices: mixer.devices.inputs || []
            }
            Level { node: mixer.source; title: "Microphone"; glyph: "󰍬" }
            Rule {}
            Caption {
                visible: !!mixer.devices.error
                text: "Sélection audio indisponible"
                x: 6
                color: mixer.accent
            }
            Option { key: "auto"; title: "Bascule automatique du casque" }
            Option { key: "pause"; title: "Pause au débranchement"; visible: !!mixer.devices.auto }
        }
    }
}
