import QtQuick 2.15
import QtQuick.Shapes

// Vue du bassin : dessine l'état de Sim avec des formes GPU. `running` à false
// (fond masqué par le verrouillage, par exemple) suspend le dessin.
Item {
    id: pond

    property bool running: true
    signal clicked()

    onWidthChanged: if (running) Sim.setSize(width, height)
    onHeightChanged: if (running) Sim.setSize(width, height)
    Component.onCompleted: if (running) Sim.setSize(width, height)
    onRunningChanged: if (running) Sim.setSize(width, height)

    function refresh() {
        for (var i = 0; i < Sim.fishN; i++) {
            var g = Sim.geometry(i)
            shadows.itemAt(i).apply(g)
            bodies.itemAt(i).apply(g)
        }
        for (var r = 0; r < ripplePool.count; r++) {
            var it = ripplePool.itemAt(r)
            if (r < Sim.ripples.length) {
                var rp = Sim.ripples[r], t = rp.t / 2.2
                var rad = rp.max * (1 - Math.pow(1 - t, 2)) + 2
                it.x = rp.x - rad; it.y = rp.y - rad
                it.width = rad * 2; it.height = rad * 2; it.radius = rad
                it.border.color = Qt.rgba(0.933, 0.918, 0.886, rp.a * (1 - t) * (1 - t))
                it.visible = true
            } else it.visible = false
        }
        for (var q = 0; q < pelletPool.count; q++) {
            var pi = pelletPool.itemAt(q)
            if (q < Sim.pellets.length) {
                pi.x = Sim.pellets[q].x - 3; pi.y = Sim.pellets[q].y - 3
                pi.opacity = 0.55 + 0.25 * Math.sin(Sim.pellets[q].age * 4)
                pi.visible = true
            } else pi.visible = false
        }
    }

    Connections {
        target: Sim
        function onFrame() { if (pond.running && pond.visible) pond.refresh() }
    }

    component FishShape: Shape {
        id: fs
        property bool shadow: false
        property var spec: ({ base: "#eeeae2", patches: [] })
        anchors.fill: parent
        x: shadow ? 10 : 0
        y: shadow ? 18 : 0
        readonly property color edge: shadow ? "#38000000" : Qt.alpha(spec.base, 0.2)
        readonly property color flesh: shadow ? "#38000000" : spec.base

        function apply(g) {
            tailLine.path = g.tail
            pecLLine.path = g.pecL
            pecRLine.path = g.pecR
            bodyLine.path = g.body
            shadeLine.path = shadow ? [] : g.shade
            sheenLine.path = shadow ? [] : g.sheen
            pelLLine.path = shadow ? [] : g.pelL
            pelRLine.path = shadow ? [] : g.pelR
            p0Line.path = g.patches.length > 0 ? g.patches[0] : []
            p1Line.path = g.patches.length > 1 ? g.patches[1] : []
            p2Line.path = g.patches.length > 2 ? g.patches[2] : []
        }

        ShapePath { strokeWidth: -1; fillColor: fs.edge; PathPolyline { id: tailLine } }
        ShapePath { strokeWidth: -1; fillColor: fs.edge; PathPolyline { id: pecLLine } }
        ShapePath { strokeWidth: -1; fillColor: fs.edge; PathPolyline { id: pecRLine } }
        ShapePath { strokeWidth: -1; fillColor: fs.edge; PathPolyline { id: pelLLine } }
        ShapePath { strokeWidth: -1; fillColor: fs.edge; PathPolyline { id: pelRLine } }
        ShapePath { strokeWidth: -1; fillColor: fs.flesh; PathPolyline { id: bodyLine } }
        ShapePath { strokeWidth: -1; fillColor: fs.shadow ? "transparent" : (fs.spec.patches.length > 0 ? fs.spec.patches[0][0] : "transparent"); PathPolyline { id: p0Line } }
        ShapePath { strokeWidth: -1; fillColor: fs.shadow ? "transparent" : (fs.spec.patches.length > 1 ? fs.spec.patches[1][0] : "transparent"); PathPolyline { id: p1Line } }
        ShapePath { strokeWidth: -1; fillColor: fs.shadow ? "transparent" : (fs.spec.patches.length > 2 ? fs.spec.patches[2][0] : "transparent"); PathPolyline { id: p2Line } }
        ShapePath { strokeWidth: -1; fillColor: "#2e000000"; PathPolyline { id: shadeLine } }
        ShapePath { strokeWidth: -1; fillColor: "#24ffffff"; PathPolyline { id: sheenLine } }
    }

    Repeater { id: ripplePool; model: 12
        delegate: Rectangle { visible: false; color: "transparent"; border.width: 1 } }
    Repeater { id: pelletPool; model: 8
        delegate: Rectangle { visible: false; width: 6; height: 6; radius: 3; color: "#e0b04a" } }
    Repeater { id: shadows; model: Sim.fishN
        delegate: FishShape { shadow: true; spec: Sim.fish[index].pal } }
    Repeater { id: bodies; model: Sim.fishN
        delegate: FishShape { spec: Sim.fish[index].pal } }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: function (m) { Sim.pointerMove(m.x, m.y) }
        onExited: Sim.pointerLeave()
        onClicked: function (m) { Sim.drop(m.x, m.y); pond.clicked() }
    }
}
