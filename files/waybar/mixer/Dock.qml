import QtQuick
import QtQuick.Shapes

// Silhouette d'un panneau suspendu à la barre : bord haut ouvert (aucun filet),
// raccords concaves en haut, coins arrondis en bas, sans bordure.
// `grow` (0..1+) : hauteur visible, la goutte descend depuis la barre.
// `neck` (0..1)  : largeur du corps ; étroit, le bas s'arrondit en goutte.
Item {
    id: dock
    property color background: "#0a0a0b"
    property color ink: "#eeeae2"
    property real grow: 1
    property real neck: 1
    readonly property real flare: 14
    readonly property real corner: 14

    // Le panneau est un cran plus clair que la barre : on voit la goutte sortir et rentrer,
    // sans filet. Le raccord reste doux grâce à l'écart de teinte très faible.
    readonly property color fill: Qt.alpha(Qt.tint(background, Qt.alpha(ink, 0.075)), 0.94)
    readonly property real h: Math.max(0, height * grow)
    readonly property real f: Math.min(flare, h / 2)
    readonly property real bodyW: Math.max(0, (width - 2 * flare) * neck)
    readonly property real w: bodyW + 2 * f
    readonly property real x0: (width - w) / 2
    // Plus le col est étroit, plus le bas est rond.
    readonly property real c: Math.max(0, Math.min(corner + (1 - neck) * 22, bodyW / 2, h - f))

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: dock.fill
            strokeColor: "transparent"
            startX: dock.x0; startY: 0
            PathArc { x: dock.x0 + dock.f; y: dock.f; radiusX: dock.f; radiusY: dock.f; direction: PathArc.Clockwise }
            PathLine { x: dock.x0 + dock.f; y: dock.h - dock.c }
            PathArc { x: dock.x0 + dock.f + dock.c; y: dock.h; radiusX: dock.c; radiusY: dock.c; direction: PathArc.Counterclockwise }
            PathLine { x: dock.x0 + dock.w - dock.f - dock.c; y: dock.h }
            PathArc { x: dock.x0 + dock.w - dock.f; y: dock.h - dock.c; radiusX: dock.c; radiusY: dock.c; direction: PathArc.Counterclockwise }
            PathLine { x: dock.x0 + dock.w - dock.f; y: dock.f }
            PathArc { x: dock.x0 + dock.w; y: 0; radiusX: dock.f; radiusY: dock.f; direction: PathArc.Clockwise }
        }
    }
}
