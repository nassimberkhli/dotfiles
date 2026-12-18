import QtQuick 2.15
import QtQuick.Effects

// Fond du bassin : eau sombre avec un halo central.
// Silence : halo bleu-gris fixe. Musique : le halo prend la couleur de la playlist jouée (bleu-gris par défaut) et un cava circulaire,
// entièrement fait de points, l'entoure. Rien n'est aléatoire : tout se lit.
//   - MÉLODIE : 36 rayons, un par zone du spectre (graves en haut et en bas, aigus sur les côtés,
//     symétrie gauche/droite). Chaque rayon est une colonne de points qui s'allument de l'intérieur
//     vers l'extérieur selon la force de la zone. Attaque immédiate, retombée douce.
//   - BEAT : une onde de lumière traverse la grille de points du centre vers l'extérieur
//     (les points qu'elle touche grossissent, virent au doré et reculent), pendant que le halo
//     gonfle et qu'un point doré flashe au cœur.
Item {
    id: bg
    anchors.fill: parent

    property bool running: true
    property real warm: Audio.active ? 1 : 0
    Behavior on warm { NumberAnimation { duration: 1800; easing.type: Easing.InOutQuad } }

    readonly property int rays: 36
    readonly property int steps: 9
    readonly property real unit: height / 1080
    readonly property real r0: height * 0.12
    readonly property real r1: height * 0.40
    property var env: new Array(36).fill(0)       // enveloppe par rayon (attaque vite, retombée douce)
    property var waves: []
    property real punch: 0
    property real hush: 0
    property real phase: 0
    property double lastT: 0
    // couleur de la playlist en cours (bleu-gris par défaut), fondue en douceur quand elle change
    property color base: Tint.color
    Behavior on base { ColorAnimation { duration: 900 } }
    function shade(f) { return f >= 1 ? Qt.lighter(base, f) : Qt.darker(base, 1 / f) }
    readonly property var cols: [shade(1.9), shade(1.8), shade(1.7), shade(1.6), shade(1.5), shade(1.4), shade(1.3), shade(1.15), shade(1.0)]

    Rectangle { anchors.fill: parent; color: "#06090b" }

    Image {
        source: "glow.png"
        smooth: true
        opacity: 0.8 * (1 - bg.warm)
        visible: opacity > 0.01
        width: bg.width * 0.95
        height: bg.height * 1.25
        x: (bg.width - width) / 2
        y: (bg.height - height) / 2
    }

    // halo orange : respire avec le niveau, gonfle sur le beat
    Image {
        source: "glow.png"
        smooth: true
        visible: bg.warm > 0.01 && bg.running
        opacity: bg.warm * Math.min(1, 0.35 + 0.8 * bg.hush + 0.5 * bg.punch)
        readonly property real k: 1 + 0.12 * Math.min(1, bg.hush * 2) + 0.25 * bg.punch
        width: bg.width * 0.6 * k; height: bg.height * 0.82 * k
        x: (bg.width - width) / 2; y: (bg.height - height) / 2
        layer.enabled: visible
        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: bg.base }
    }

    // flash doré au cœur sur chaque beat
    Image {
        source: "glow.png"
        smooth: true
        visible: bg.warm > 0.01 && bg.running && bg.punch > 0.01
        opacity: bg.warm * Math.min(1, bg.punch * 1.3)
        width: bg.height * 0.26 * (0.7 + 0.6 * bg.punch); height: width
        x: (bg.width - width) / 2; y: (bg.height - height) / 2
        layer.enabled: visible
        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: bg.shade(1.8) }
    }

    Item {
        anchors.fill: parent
        visible: bg.warm > 0.01 && bg.running
        opacity: bg.warm
        Repeater {
            id: pool
            model: bg.rays * bg.steps
            delegate: Rectangle { visible: true; width: 3; height: 3; radius: 1.5; color: "#ec7a32"; opacity: 0.0 }
        }
    }

    function band(u) {
        var b = Audio.bands, x = u * (b.length - 1), i = Math.floor(x), f = x - i
        return b[i] * (1 - f) + b[Math.min(i + 1, b.length - 1)] * f
    }

    function tick() {
        var now = Date.now(), dt = lastT ? Math.min(0.06, (now - lastT) / 1000) : 0.02
        lastT = now
        punch *= Math.pow(0.0008, dt)
        hush += (Audio.level - hush) * Math.min(1, dt * 4)
        phase += dt * 0.10                                   // rotation lente et régulière

        // ondes de beat : 0 -> 1 du centre vers l'extérieur en 0,7 s
        var ws = []
        for (var w = 0; w < waves.length; w++) { waves[w].t += dt / 0.7; if (waves[w].t < 1.25) ws.push(waves[w]) }
        waves = ws

        var cx = width / 2, cy = height / 2, N = rays, K = steps
        for (var i = 0; i < N; i++) {
            var m = i < N / 2 ? i / (N / 2) : (N - i) / (N / 2)     // 0..1..0 : miroir
            var u = 1 - Math.abs(Math.cos(i / N * Math.PI * 2))      // graves en haut/bas, aigus sur les côtés
            var v = Math.min(1, band(u) * (0.9 + 0.8 * u))           // les aigus sont faibles : on les relève un peu
            env[i] = v > env[i] ? v : env[i] * 0.86 + v * 0.14
            var ang = i / N * Math.PI * 2 + phase
            var ca = Math.cos(ang), sa = Math.sin(ang)
            for (var k = 0; k < K; k++) {
                var it = pool.itemAt(i * K + k)
                if (!it) continue
                var f = k / (K - 1)
                // allumage : le point k s'allume quand la force dépasse son seuil (transition douce)
                var lit = Math.max(0, Math.min(1, (env[i] * 1.1 - f * 0.95) * K * 0.6))
                // onde de beat : bosse gaussienne qui traverse la grille
                var wv = 0
                for (var q = 0; q < waves.length; q++) {
                    var dd = (f - waves[q].t) / 0.13
                    wv += waves[q].s * Math.exp(-dd * dd) * Math.max(0, 1 - waves[q].t * 0.6)
                }
                wv = Math.min(1, wv)
                var rad = r0 + (r1 - r0) * f + height * 0.03 * wv
                var size = (1.2 + 2.4 * lit * (1 - 0.35 * f) + 2.8 * wv) * unit
                it.width = size * 2; it.height = size * 2; it.radius = size
                it.x = cx + ca * rad - size; it.y = cy + sa * rad * 0.9 - size
                it.color = wv > 0.35 ? cols[0] : cols[k]
                it.opacity = Math.min(1, 0.07 + 0.85 * lit + 0.9 * wv)
            }
        }
    }

    Connections {
        target: Audio
        enabled: bg.running && bg.warm > 0.01
        function onFrame() { bg.tick() }
        function onBeat(s) { bg.punch = Math.max(bg.punch, s); bg.waves.push({ t: 0, s: s }) }
    }
}
