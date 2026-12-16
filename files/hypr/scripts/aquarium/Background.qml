import QtQuick 2.15

// Fond du bassin : eau sombre avec un halo central fixe (aucun mouvement, aucun rendu
// supplémentaire en dehors des poissons).
Item {
    id: bg
    anchors.fill: parent

    property bool running: true

    Rectangle { anchors.fill: parent; color: "#06090b" }
    Image {
        source: "glow.png"
        smooth: true
        opacity: 0.8
        width: bg.width * 0.95
        height: bg.height * 1.25
        x: (bg.width - width) / 2
        y: (bg.height - height) / 2
    }
}
