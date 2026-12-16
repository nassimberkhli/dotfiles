import QtQuick 2.15

// Fond du bassin : eau sombre et lueurs lentes (caustiques). Les lueurs suivent le
// rythme de la simulation (Sim.frame) : aucune animation propre, donc pas de rendu
// supplémentaire. `running` à false (fond masqué) suspend le mouvement.
Item {
    id: bg
    anchors.fill: parent

    property bool running: true

    Rectangle { anchors.fill: parent; color: "#07090b" }

    // [vitesse x, vitesse y, phase, taille relative, opacité]
    readonly property var specs: [
        [0.00031, 0.00023, 0.0, 0.62, 0.55], [0.00022, 0.00029, 1.7, 0.50, 0.45],
        [0.00027, 0.00019, 3.1, 0.70, 0.40], [0.00018, 0.00033, 4.4, 0.46, 0.50],
        [0.00035, 0.00021, 5.6, 0.58, 0.35], [0.00024, 0.00026, 2.4, 0.66, 0.42]
    ]

    Repeater {
        id: glows
        model: bg.specs.length
        delegate: Image {
            source: "glow.png"
            smooth: true
            opacity: bg.specs[index][4]
            width: bg.height * bg.specs[index][3] * 1.6
            height: width
            x: bg.width / 2 - width / 2
            y: bg.height / 2 - height / 2
        }
    }

    function drift() {
        var t = Date.now()
        for (var i = 0; i < specs.length; i++) {
            var s = specs[i], g = glows.itemAt(i)
            if (!g) continue
            g.x = bg.width * (0.5 + 0.42 * Math.sin(t * s[0] + s[2])) - g.width / 2
            g.y = bg.height * (0.5 + 0.40 * Math.cos(t * s[1] + s[2] * 1.3)) - g.height / 2
        }
    }

    Connections {
        target: Sim
        function onFrame() { if (bg.running && bg.visible) bg.drift() }
    }
    Component.onCompleted: drift()
}
