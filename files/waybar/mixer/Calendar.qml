import QtQuick

// Calendrier du mois ; la molette change de mois.
Item {
    id: cal
    property color ink: "#eeeae2"
    property color accent: "#e0b04a"
    property color background: "#0a0a0b"
    property int maxHeight: 720
    property real grow: 1
    property real neck: 1
    property int offset: 0
    property date now: new Date()
    readonly property real flare: 14
    readonly property var months: ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
                                   "août", "septembre", "octobre", "novembre", "décembre"]
    readonly property date view: new Date(now.getFullYear(), now.getMonth() + offset, 1)
    readonly property int first: (view.getDay() + 6) % 7
    readonly property int count: new Date(view.getFullYear(), view.getMonth() + 1, 0).getDate()
    readonly property int rows: Math.ceil((first + count) / 7)

    implicitWidth: 7 * 34 + 2 * 14 + 2 * flare
    implicitHeight: 13 + 34 + 24 + rows * 28 + 13
    onVisibleChanged: if (visible) { now = new Date(); offset = 0 }

    Dock {
        anchors.fill: parent
        ink: cal.ink
        background: cal.background
        grow: cal.grow
        neck: cal.neck
    }

    WheelHandler {
        property real acc: 0
        onWheel: event => {
            acc += event.angleDelta.y
            if (Math.abs(acc) >= 120) {
                cal.offset = Math.max(-1200, Math.min(1200, cal.offset + (acc < 0 ? 1 : -1)))
                acc = 0
            }
        }
    }

    Text {
        x: 14 + cal.flare
        y: 13
        height: 34
        verticalAlignment: Text.AlignVCenter
        color: cal.ink
        font.family: "Adwaita Sans"
        font.pixelSize: 13
        font.weight: Font.DemiBold
        text: cal.months[cal.view.getMonth()] + " " + cal.view.getFullYear()
    }

    Grid {
        x: 14 + cal.flare
        y: 13 + 34
        columns: 7
        Repeater {
            model: ["Lu", "Ma", "Me", "Je", "Ve", "Sa", "Di"]
            delegate: Text {
                required property string modelData
                width: 34
                height: 24
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: cal.ink
                opacity: 0.45
                font.family: "Adwaita Sans"
                font.pixelSize: 11
                text: modelData
            }
        }
        Repeater {
            model: cal.rows * 7
            delegate: Item {
                id: cell
                required property int index
                readonly property int day: index - cal.first + 1
                readonly property bool valid: day >= 1 && day <= cal.count
                readonly property bool today: valid && cal.offset === 0 && day === cal.now.getDate()
                width: 34
                height: 28
                Rectangle {
                    visible: cell.today
                    anchors.centerIn: parent
                    width: 26
                    height: 24
                    radius: 8
                    color: cal.accent
                }
                Text {
                    anchors.centerIn: parent
                    visible: cell.valid
                    text: cell.day
                    font.family: "Adwaita Sans"
                    font.pixelSize: 13
                    font.weight: cell.today ? Font.Bold : Font.Medium
                    font.features: { "tnum": 1 }
                    color: cell.today ? cal.background : cal.ink
                    opacity: cell.today ? 1 : (cell.index % 7 >= 5 ? 0.5 : 0.85)
                }
            }
        }
    }
}
