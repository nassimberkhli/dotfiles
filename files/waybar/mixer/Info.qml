import QtQuick

// Panneau d'information générique (réseau, batterie, serveur, alimentation).
Item {
    id: info
    property color ink: "#eeeae2"
    property color accent: "#e0b04a"
    property color background: "#0a0a0b"
    property var panel: ({})
    property int maxHeight: 720
    property real grow: 1
    property real neck: 1
    readonly property real flare: 14

    implicitWidth: 252 + 2 * 14 + 2 * flare
    implicitHeight: Math.min(maxHeight, body.height + 26)

    Dock {
        anchors.fill: parent
        ink: info.ink
        background: info.background
        grow: info.grow
        neck: info.neck
    }

    component Caption: Text {
        color: info.ink
        font.family: "Adwaita Sans"
        font.pixelSize: 13
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    Flickable {
        anchors.fill: parent
        anchors.topMargin: 13
        anchors.bottomMargin: 13
        anchors.leftMargin: 14 + info.flare
        anchors.rightMargin: 14 + info.flare
        clip: true
        contentHeight: body.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: body
            width: 252
            Item {
                width: parent.width
                height: 34
                Caption {
                    id: glyph
                    width: 26
                    height: parent.height
                    font.family: "Symbols Nerd Font"
                    font.pixelSize: 17
                    horizontalAlignment: Text.AlignHCenter
                    color: info.accent
                    text: info.panel.glyph || ""
                }
                Caption {
                    x: 32
                    width: parent.width - 32
                    height: parent.height
                    font.weight: Font.DemiBold
                    text: info.panel.title || ""
                }
            }
            Repeater {
                model: info.panel.items || []
                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property string kind: modelData.t
                    width: body.width
                    height: kind === "head" ? 34 : kind === "bar" ? 38 : 24
                    Rectangle {
                        visible: row.kind === "head"
                        width: parent.width
                        height: 1
                        y: 6
                        color: Qt.alpha(info.ink, 0.10)
                    }
                    Caption {
                        visible: row.kind === "head"
                        y: 10
                        width: parent.width
                        height: 24
                        font.weight: Font.DemiBold
                        text: row.modelData.k
                    }
                    Caption {
                        visible: row.kind === "note"
                        width: parent.width
                        height: parent.height
                        font.pixelSize: 12
                        opacity: 0.55
                        text: row.modelData.k
                    }
                    Caption {
                        visible: row.kind === "row" || row.kind === "bar"
                        width: parent.width - valueText.implicitWidth - 12
                        height: row.kind === "bar" ? 22 : parent.height
                        opacity: row.kind === "row" ? 0.62 : 1
                        font.weight: row.kind === "bar" ? Font.DemiBold : Font.Medium
                        text: row.modelData.k
                    }
                    Caption {
                        id: valueText
                        visible: row.kind === "row" || row.kind === "bar"
                        anchors.right: parent.right
                        height: row.kind === "bar" ? 22 : parent.height
                        text: row.modelData.v ?? ""
                    }
                    Rectangle {
                        visible: row.kind === "bar"
                        y: 27
                        width: parent.width
                        height: 4
                        radius: 2
                        color: Qt.alpha(info.ink, 0.12)
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(100, row.modelData.p ?? 0)) / 100
                            height: parent.height
                            radius: 2
                            color: info.accent
                            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }
    }
}
