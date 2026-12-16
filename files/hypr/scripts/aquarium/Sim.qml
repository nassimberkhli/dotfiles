pragma Singleton
import QtQuick

// Simulation unique du bassin (carpes, nourriture, ondulations), partagée entre
// le fond d'écran et l'écran de verrouillage : les mêmes poissons restent en
// place quand on verrouille. Les vues (Pond.qml) ne font que dessiner.
Item {
    id: sim

    property int fishCount: 8

    property var fish: []
    property var pellets: []
    property var ripples: []
    property real mx: -1
    property real my: -1
    property real lastMove: 0
    property real mouseSpeed: 0
    property double last: Date.now()
    property bool ready: false
    property int fishN: 0

    // robes : fond + taches [couleur, début, fin] (0 = tête, 1 = queue)
    readonly property var palettes: [
        { base: "#f1ece0", patches: [["#cf3b27", 0.08, 0.38], ["#ec8a3c", 0.50, 0.78]] },
        { base: "#e9c25c", patches: [["#f1ece0", 0.35, 0.65], ["#cf3b27", 0.08, 0.26]] },
        { base: "#e8e2d4", patches: [["#2c2f38", 0.08, 0.38], ["#cf3b27", 0.50, 0.78]] },
        { base: "#d9d4c6", patches: [["#cf3b27", 0.10, 0.40], ["#cf3b27", 0.50, 0.78]] },
        { base: "#ec8a3c", patches: [["#f1ece0", 0.40, 0.72]] },
        { base: "#f1ece0", patches: [["#cf3b27", 0.12, 0.40], ["#2c2f38", 0.50, 0.62], ["#2c2f38", 0.70, 0.80]] },
        { base: "#33363e", patches: [["#7692ac", 0.15, 0.50], ["#e8e2d4", 0.62, 0.78]] },
        { base: "#e8e2d4", patches: [["#cf3b27", 0.05, 0.30], ["#cf3b27", 0.45, 0.75]] }
    ]

    // formes de queue : longueur, écartement, creux au centre, ondulation, arrondi
    readonly property var tails: [
        { len: 1.0, spread: 0.62, notch: 0.70, wave: 1.0, round: false },  // fourche classique
        { len: 1.0, spread: 0.70, notch: 1.00, wave: 1.0, round: true },   // éventail arrondi
        { len: 1.0, spread: 0.85, notch: 0.38, wave: 1.2, round: false },  // papillon, creux profond
        { len: 1.7, spread: 0.55, notch: 0.85, wave: 2.2, round: true },   // voile longue et ondulante
        { len: 2.1, spread: 0.30, notch: 0.15, wave: 2.6, round: false }   // ruban effilé
    ]

    function rnd(a, b) { return a + Math.random() * (b - a) }
    function ripple(x, y, max, alpha) { ripples.push({ x: x, y: y, t: 0, max: max, a: alpha }) }

    function init() {
        var out = []
        for (var i = 0; i < fishCount; i++) {
            var len = height * rnd(0.095, 0.19)
            var h = rnd(-Math.PI, Math.PI)
            var x = rnd(width * 0.05, width * 0.95), y = rnd(height * 0.05, height * 0.95)
            var N = 14, sp = []
            for (var k = 0; k < N; k++)
                sp.push({ x: x - Math.cos(h) * k * len / (N - 1), y: y - Math.sin(h) * k * len / (N - 1) })
            out.push({ x: x, y: y, h: h, wh: h, v: 40, burst: 0, phase: rnd(0, 6),
                       len: len, sp: sp, pal: palettes[i % palettes.length],
                       tail: tails[(i * 3 + Math.floor(rnd(0, 2))) % tails.length],
                       girth: rnd(0.9, 1.15),
                       curious: i % 4 !== 0, speed: len * rnd(0.35, 0.55) })
        }
        fish = out
        ready = true
        fishN = out.length
    }

    function step(dt) {
        var now = Date.now()
        var interested = mx >= 0 && now - lastMove < 4500
        for (var i = 0; i < fish.length; i++) {
            var f = fish[i]
            var tx = null, ty = null, slow = 1

            var best = -1, bd = 1e9
            for (var p = 0; p < pellets.length; p++) {
                var d = Math.hypot(pellets[p].x - f.x, pellets[p].y - f.y)
                if (d < bd) { bd = d; best = p }
            }
            if (best >= 0) {
                tx = pellets[best].x; ty = pellets[best].y
                if (bd < f.len * 0.12) {
                    ripple(tx, ty, 46, 0.35)
                    pellets.splice(best, 1)
                    f.burst = 30
                }
            } else if (interested && f.curious) {
                var dm = Math.hypot(mx - f.x, my - f.y)
                if (dm > f.len * 1.1) { tx = mx; ty = my; slow = Math.min(1, dm / 260) + 0.25 }
            }

            if (mouseSpeed > 1600 && mx >= 0 && Math.hypot(mx - f.x, my - f.y) < 240) {
                f.wh = Math.atan2(f.y - my, f.x - mx)
                f.burst = f.len * 0.9
                tx = null
            }

            var desired
            if (tx !== null) desired = Math.atan2(ty - f.y, tx - f.x)
            else {
                f.wh += (Math.random() - 0.5) * 1.1 * dt
                var m = f.len * 1.2
                if (f.x < m || f.x > width - m || f.y < m || f.y > height - m)
                    f.wh = Math.atan2(height / 2 - f.y, width / 2 - f.x)
                desired = f.wh
            }
            var diff = Math.atan2(Math.sin(desired - f.h), Math.cos(desired - f.h))
            var maxTurn = Math.max(0.45, f.v / (f.len * 0.7)) * dt
            f.h += Math.max(-maxTurn, Math.min(maxTurn, diff))

            f.burst *= Math.exp(-2.2 * dt)
            f.v = (f.speed * slow) * (0.75 + 0.25 * Math.sin(f.phase * 0.35)) + f.burst
            f.x += Math.cos(f.h) * f.v * dt
            f.y += Math.sin(f.h) * f.v * dt
            f.x = Math.max(-20, Math.min(width + 20, f.x))
            f.y = Math.max(-20, Math.min(height + 20, f.y))
            f.phase += dt * (3.2 + f.v / (f.len * 0.1))

            var seg = f.len / (f.sp.length - 1)
            f.sp[0].x = f.x; f.sp[0].y = f.y
            for (var k = 1; k < f.sp.length; k++) {
                var a = f.sp[k - 1], b = f.sp[k]
                var dx = b.x - a.x, dy = b.y - a.y
                var dl = Math.hypot(dx, dy) || 1
                b.x = a.x + dx / dl * seg
                b.y = a.y + dy / dl * seg
            }
        }
        mouseSpeed *= Math.exp(-6 * dt)
        for (var r = ripples.length - 1; r >= 0; r--) {
            ripples[r].t += dt
            if (ripples[r].t > 2.2) ripples.splice(r, 1)
        }
        for (var q = pellets.length - 1; q >= 0; q--) {
            pellets[q].age += dt
            if (pellets[q].age > 18) pellets.splice(q, 1)
        }
    }

    function outline(f) {
        var N = f.sp.length, L = [], R = []
        for (var i = 0; i < N; i++) {
            var p = f.sp[i]
            var a = i === 0 ? f.h : Math.atan2(f.sp[i - 1].y - p.y, f.sp[i - 1].x - p.x)
            var nx = -Math.sin(a), ny = Math.cos(a)
            var t = i / (N - 1)
            var sway = Math.sin(f.phase - i * 0.5) * (0.25 + Math.min(1, f.v / (f.len * 0.7))) * f.len * 0.05 * t
            var cx = p.x + nx * sway, cy = p.y + ny * sway
            var prof = Math.pow(Math.sin(Math.PI * Math.min(1, t * 0.85 + 0.1)), 0.7) * (1 - 0.4 * t * t)
            var w = f.len * 0.125 * f.girth * prof
            L.push({ x: cx + nx * w, y: cy + ny * w, a: a, cx: cx, cy: cy })
            R.push({ x: cx - nx * w, y: cy - ny * w, a: a, cx: cx, cy: cy })
        }
        return { L: L, R: R }
    }

    // contour de la queue : du côté gauche au côté droit, selon la forme du poisson
    function tailPoints(f, o) {
        var N = f.sp.length, T = f.tail
        var last = o.L[N - 1], lastR = o.R[N - 1]
        var dx = Math.cos(last.a), dy = Math.sin(last.a)
        var nx = -dy, ny = dx
        var cx = (last.x + lastR.x) / 2, cy = (last.y + lastR.y) / 2
        var fl = f.len * 0.3 * T.len
        var spread = fl * T.spread / T.len * 1.0
        var flutter = Math.sin(f.phase - N * 0.5 - 0.6) * f.len * 0.095 * T.wave
        var pts = [last], steps = 9
        for (var s = 0; s < steps; s++) {
            var u = 1 - 2 * s / (steps - 1)
            var au = Math.abs(u)
            var d = T.round ? fl * (T.notch + (1 - T.notch) * Math.cos(u * Math.PI / 2))
                            : fl * (T.notch + (1 - T.notch) * au)
            var ripple = Math.sin(f.phase * 1.1 - d / (f.len * 0.08)) * f.len * 0.025 * (T.wave - 0.8) * (d / fl)
            var lat = u * spread * (T.round ? 1 : 1) + flutter * (d / fl) + ripple
            pts.push({ x: cx - dx * d + nx * lat, y: cy - dy * d + ny * lat })
        }
        pts.push(lastR)
        return pts
    }

    // moitié du corps (ventre ombré) ou bande étroite le long du dos (reflet)
    function shadePts(o, side, f0, f1) {
        var s = side > 0 ? o.L : o.R, out = []
        for (var i = 0; i < s.length; i++) {
            var c = s[i], e = { x: (o.L[i].x + o.R[i].x) / 2, y: (o.L[i].y + o.R[i].y) / 2 }
            out.push(Qt.point(e.x + (c.x - e.x) * f1, e.y + (c.y - e.y) * f1))
        }
        for (var j = s.length - 1; j >= 0; j--) {
            var c2 = s[j], e2 = { x: (o.L[j].x + o.R[j].x) / 2, y: (o.L[j].y + o.R[j].y) / 2 }
            out.push(Qt.point(e2.x + (c2.x - e2.x) * f0, e2.y + (c2.y - e2.y) * f0))
        }
        return out
    }

    function pec(f, o, side, i0, i1, scale) {
        var k0 = i0 === undefined ? 3 : i0, k1 = i1 === undefined ? 5 : i1, sc = scale === undefined ? 1.35 : scale
        var s = side > 0 ? o.L : o.R, sg = side > 0 ? 1 : -1
        var a0 = s[k0], a1 = s[k1]
        var ang = a0.a
        var px = -Math.sin(ang) * sg, py = Math.cos(ang) * sg
        var sweep = 0.5 + 0.5 * Math.sin(f.phase * 0.8)
        return [a0, { x: a0.x + px * f.len * (0.07 + 0.05 * sweep) * sc - Math.cos(ang) * f.len * 0.12 * sc,
                      y: a0.y + py * f.len * (0.07 + 0.05 * sweep) * sc - Math.sin(ang) * f.len * 0.12 * sc }, a1]
    }


    signal frame()

    function pts(arr) {
        var out = []
        for (var i = 0; i < arr.length; i++) out.push(Qt.point(arr[i].x, arr[i].y))
        return out
    }

    function bandPts(o, i0, i1) {
        var out = []
        for (var i = i0; i <= i1; i++) out.push(Qt.point(o.L[i].x, o.L[i].y))
        for (var j = i1; j >= i0; j--) out.push(Qt.point(o.R[j].x, o.R[j].y))
        return out
    }

    // formes (ombre + corps) du poisson i, prêtes à être dessinées
    function geometry(i) {
        var f = fish[i]
        var o = outline(f), N = f.sp.length
        var g = { tail: pts(tailPoints(f, o)), pecL: pts(pec(f, o, 1)), pecR: pts(pec(f, o, -1)),
                  pelL: pts(pec(f, o, 1, 8, 10, 0.55)), pelR: pts(pec(f, o, -1, 8, 10, 0.55)),
                  body: bandPts(o, 0, N - 1), shade: shadePts(o, -1, 0.0, 1.0),
                  sheen: shadePts(o, 1, 0.3, 0.7), patches: [] }
        for (var k = 0; k < f.pal.patches.length; k++) {
            var pt = f.pal.patches[k]
            g.patches.push(bandPts(o, Math.round(pt[1] * (N - 1)), Math.round(pt[2] * (N - 1))))
        }
        return g
    }

    function setSize(w, h) {
        if (w > 0 && h > 0 && (w !== width || h !== height)) { width = w; height = h }
    }

    function pointerMove(x, y) {
        var now = Date.now()
        if (mx >= 0) {
            var dt = Math.max(1, now - lastMove) / 1000
            mouseSpeed = Math.max(mouseSpeed, Math.hypot(x - mx, y - my) / dt)
        }
        mx = x; my = y; lastMove = now
    }
    function pointerLeave() { mx = -1 }
    function drop(x, y) {
        if (pellets.length < 8) pellets.push({ x: x, y: y, age: 0 })
        ripple(x, y, 70, 0.4)
    }

    function tick() {
        if (!ready) { if (width > 0 && height > 0) init(); else return }
        var nowMs = Date.now()
        var dt = Math.min(0.05, (nowMs - last) / 1000)
        last = nowMs
        step(dt)
        frame()
    }

    Timer { interval: 50; running: true; repeat: true; onTriggered: sim.tick() }

    // gouttes discrètes à la surface
    Timer {
        interval: 6000; running: true; repeat: true
        onTriggered: {
            if (sim.ready) sim.ripple(sim.rnd(0.1, 0.9) * sim.width, sim.rnd(0.1, 0.9) * sim.height, sim.rnd(60, 110), 0.14)
            interval = sim.rnd(4000, 9000)
        }
    }
}
