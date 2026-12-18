pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Panneau musique (survol du cava) : reprend la logique de rmpc/player.py sans le champ lien,
// habillé comme le mélangeur. Bassin de koï, morceau en cours + commandes, vrai cava, recherche,
// onglets Tracks / Playlists. Les actions passent par scripts/music.py.
Item {
    id: music
    property color ink: "#eeeae2"
    property color accent: "#e0b04a"
    property color secondary: "#7692ac"
    property color background: "#0a0a0b"
    property int maxHeight: 720
    property real grow: 1
    property real neck: 1
    property bool active: false
    readonly property bool busy: search.activeFocus || nameField.activeFocus

    readonly property real flare: 14
    readonly property int contentWidth: 360
    implicitWidth: contentWidth + 2 * 13 + 2 * flare
    implicitHeight: Math.min(maxHeight, body.height + 26)

    readonly property string home: Quickshell.env("HOME")
    readonly property string script: home + "/.config/waybar/scripts/music.py"

    // ── état ───────────────────────────────────────────────────────────────
    property var lib: ({tracks: [], playlists: []})
    property var pal: ({"BG": "#0a0a0b", "1": "#eeeae2", "2": "#ec7a32", "3": "#e0b04a",
                        "4": "#7692ac", "6": "#5c5f69", "7": "#6f9f8f"})
    property var levels: []
    property int tab: 0
    property string query: ""
    property string expanded: ""
    property string pickerFor: ""
    property string armed: ""
    property bool creating: false
    property bool importing: false
    property string pendingTrack: ""
    property string colorFor: ""
    property string renameFor: ""      // "pl:<id>" ou "track:<id>" en cours de renommage
    property string message: ""

    readonly property var player: Mpris.players.values.find(p => (p.dbusName || "").indexOf("mpd") >= 0) ?? null
    readonly property bool playing: player?.isPlaying ?? false
    readonly property var current: {
        const m = /^yt\/([^.]+)\./.exec(player?.trackTitle ?? "")
        return m ? lib.tracks.find(t => t.id === m[1]) ?? null : null
    }
    readonly property string title: current?.title || (player?.trackTitle || "")
    readonly property string subtitle: current?.channel
        || (player?.trackArtist && player.trackArtist !== "unknown artist" ? player.trackArtist : "")

    function g(code) { return String.fromCodePoint(code) }
    readonly property string iPrev: g(0xF04AE)
    readonly property string iNext: g(0xF04AD)
    readonly property string iPlay: g(0xF040A)
    readonly property string iPause: g(0xF03E4)
    readonly property string iShuffle: g(0xF049D)
    readonly property string iSearch: g(0xF0349)
    readonly property string iPlus: g(0xF0415)
    readonly property string iTrash: g(0xF01B4)
    readonly property string iPalette: g(0xF03D8)
    readonly property string iEdit: g(0xF03EB)
    readonly property string iCheck: g(0xF012C)
    readonly property string iClose: g(0xF0156)

    function mmss(x) {
        if (!isFinite(x) || x < 0) return "--:--"
        x = Math.floor(x)
        return Math.floor(x / 60) + ":" + String(x % 60).padStart(2, "0")
    }
    function say(text) {
        message = text
        messageTimer.restart()
    }
    function run(args) {
        Quickshell.execDetached(["/usr/bin/python3", script].concat(args))
        reloadTimer.restart()
    }
    function importUrl(url) {
        if (importing) return
        importing = true
        importProc.command = ["/usr/bin/python3", script, "import-url", url]
        importProc.running = true
        say("Import en cours…")
    }
    function toTop() { list.positionViewAtBeginning() }
    function reset() {
        search.text = ""
        expanded = ""
        pickerFor = ""
        armed = ""
        creating = false
        colorFor = ""
        renameFor = ""
        nameField.text = ""
        search.focus = false
        nameField.focus = false
        music.toTop()
    }
    function filt(items, key) {
        const toks = query.toLowerCase().split(/\s+/).filter(t => t)
        return items.filter(i => toks.every(t => key(i).toLowerCase().indexOf(t) >= 0))
    }
    readonly property var shownTracks: filt(lib.tracks, t => t.title + " " + t.channel)
    readonly property var shownPlaylists: filt(lib.playlists, p => p.title)
    readonly property var rows: {
        const out = []
        if (tab === 0) {
            for (const t of shownTracks) {
                out.push({kind: "track", id: t.id, title: t.title, sub: t.channel})
                if (pickerFor === t.id) {
                    for (const p of lib.playlists)
                        out.push({kind: "pickrow", id: p.id, track: t.id, title: p.title, has: p.tracks.indexOf(t.id) >= 0})
                    out.push({kind: "picknew", id: "new", track: t.id})
                }
            }
        } else {
            const byId = {}
            for (const t of lib.tracks) byId[t.id] = t
            for (const p of shownPlaylists) {
                out.push({kind: "pl", id: p.id, title: p.title, sub: p.tracks.length + " titres", color: p.color ?? ""})
                if (expanded === p.id) {
                    const items = [...new Set(p.tracks)].filter(i => byId[i])
                    if (!items.length) out.push({kind: "sub", id: p.id + "-empty", title: "Playlist vide"})
                    items.forEach((i, n) => out.push({kind: "sub", id: p.id + "-" + i, title: (n + 1) + ". " + byId[i].title}))
                }
            }
        }
        return out
    }

    // Un ListModel mis à jour par différences (et non un tableau JS comme modèle) : le ListView ne se
    // réinitialise pas, donc le défilement est conservé (ouverture du sélecteur, ✓ d'une playlist…).
    ListModel { id: rowsModel }
    function syncRows() {
        const r = rows.map(o => ({kind: o.kind, rid: o.id, title: o.title ?? "", sub: o.sub ?? "",
                                  track: o.track ?? "", has: o.has ?? false, color: o.color ?? ""}))
        const n = rowsModel.count
        const same = (a, b) => rowsModel.get(a).kind === r[b].kind && rowsModel.get(a).rid === r[b].rid
        let head = 0
        while (head < n && head < r.length && same(head, head)) head++
        let tail = 0
        while (tail < n - head && tail < r.length - head && same(n - 1 - tail, r.length - 1 - tail)) tail++
        // seul le bloc qui diffère est retiré / inséré : le reste de la liste ne bouge pas
        if (n - head - tail > 0) rowsModel.remove(head, n - head - tail)
        for (let k = head; k < r.length - tail; k++) rowsModel.insert(k, r[k])
        for (let k = 0; k < r.length; k++) {
            const m = rowsModel.get(k)
            for (const f of ["title", "sub", "track", "has", "color"])
                if (m[f] !== r[k][f]) rowsModel.setProperty(k, f, r[k][f])
        }
    }
    onRowsChanged: syncRows()
    Component.onCompleted: syncRows()
    Timer { id: messageTimer; interval: 4500; onTriggered: music.message = "" }
    Timer { id: armTimer; interval: 4000; onTriggered: music.armed = "" }
    Timer { id: reloadTimer; interval: 700; onTriggered: libFile.reload() }
    onActiveChanged: if (active) { libFile.reload(); palFile.reload() }

    // ── données ────────────────────────────────────────────────────────────
    FileView {
        id: libFile
        path: music.home + "/.config/rmpc/library.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text())
                music.lib = {tracks: d.tracks || [], playlists: d.playlists || []}
            } catch (e) {}
        }
    }
    FileView {
        id: palFile
        path: music.home + "/.config/color.sh"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const p = Object.assign({}, music.pal)
            const re = /COLOR_(BG|[1-7])="(#[0-9a-fA-F]{6})"/g
            let m
            while ((m = re.exec(text())) !== null) p[m[1]] = m[2]
            music.pal = p
        }
    }
    Process {
        id: importProc
        onExited: code => {
            music.importing = false
            libFile.reload()
            music.say(code === 0 ? "Son ajouté" : "Échec de l'import")
        }
    }
    Process {
        // « auto » écoute le micro par défaut : on vise le moniteur de la sortie audio courante.
        command: ["sh", "-c", "conf=\"$XDG_RUNTIME_DIR/waybar-panel-cava.conf\"; "
            + "sed \"s|^source = .*|source = $(pactl get-default-sink).monitor|\" \"$1\" > \"$conf\"; exec cava -p \"$conf\"",
            "sh", music.home + "/.config/waybar/mixer/panel-cava.conf"]
        running: music.active
        stdout: SplitParser {
            onRead: data => {
                const v = data.split(";").filter(s => s !== "").map(Number)
                if (v.length) music.levels = v
            }
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: music.active && music.playing
        onTriggered: music.player?.positionChanged()
    }

    Dock {
        anchors.fill: parent
        ink: music.ink
        background: music.background
        grow: music.grow
        neck: music.neck
    }

    // ── éléments communs ───────────────────────────────────────────────────
    component Caption: Text {
        color: music.ink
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
        color: Qt.alpha(music.ink, 0.10)
    }
    // Petit bouton-icône rond.
    component IconButton: Rectangle {
        id: btn
        property string glyph
        property bool on: false
        property bool primary: false
        property bool warn: false
        property int size: 36
        signal clicked
        width: size
        height: size
        radius: size / 2
        opacity: enabled ? 1 : 0.4
        color: primary ? (area.containsMouse ? Qt.lighter(music.accent, 1.12) : music.accent)
            : area.containsMouse ? Qt.alpha(music.ink, 0.12) : "transparent"
        Glyph {
            anchors.fill: parent
            text: btn.glyph
            font.pixelSize: btn.primary ? 20 : btn.size > 28 ? 17 : 14
            color: btn.primary ? music.background : btn.on || btn.warn ? music.accent : music.ink
            opacity: btn.primary || btn.on || btn.warn || area.containsMouse ? 1 : 0.75
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    // Bassin de koï : ancien fish.py (les poissons nagent en lecture, flottent en pause).
    component Pond: Item {
        id: pond
        readonly property int rowsCount: 5
        readonly property real charW: Math.max(1, metrics.advanceWidth)
        readonly property int cols: Math.max(20, Math.floor(width / charW))
        property var fishes: []
        property var bubbles: []
        property real t: 0
        property real last: 0
        property string html: ""
        height: rowsCount * 15

        readonly property var koiR: [["    ,-.   ", "><((((º>  ", "    `-'   "], ["    ,-.   ", "<>((((º>  ", "    `-'   "]]
        readonly property var koiL: [["   .-,    ", "  <º))))><", "   '-`    "], ["   .-,    ", "  <º))))<>", "   '-`    "]]
        readonly property var smallR: [["~(º>"], ["-(º>"]]
        readonly property var smallL: [["<º)~"], ["<º)-"]]

        TextMetrics { id: metrics; font: text.font; text: "M" }
        Text {
            id: text
            font.family: "CaskaydiaCove Nerd Font Mono"
            font.pixelSize: 12
            lineHeight: 15
            lineHeightMode: Text.FixedHeight
            textFormat: Text.RichText
            wrapMode: Text.NoWrap
            color: music.ink
            text: pond.html
        }

        function mix(a, b, k) {
            const p = s => [1, 3, 5].map(i => parseInt(s.substr(i, 2), 16))
            const A = p(a), B = p(b)
            return "#" + A.map((v, i) => Math.round(v + (B[i] - v) * k).toString(16).padStart(2, "0")).join("")
        }
        function sprite(f) {
            const frame = Math.floor(t * 3 + f.phase) % 2
            return (f.small ? (f.dir > 0 ? smallR : smallL) : (f.dir > 0 ? koiR : koiL))[frame]
        }
        function make(small, color, accent) {
            return {small, color, accent, dir: Math.random() < 0.5 ? -1 : 1,
                x: Math.random() * Math.max(1, cols - 12), y: 1 + Math.random() * 1.5,
                speed: small ? 5 + Math.random() * 3 : 3 + Math.random() * 2, phase: Math.random() * 6.28}
        }
        function step(f, dt, swim) {
            const spd = swim ? f.speed : f.speed * 0.12
            f.x += f.dir * spd * dt
            const w = sprite(f)[0].length
            if (f.x > cols - w) { f.x = cols - w; f.dir = -1 }
            else if (f.x < 0) { f.x = 0; f.dir = 1 }
            f.phase += dt * 0.6
            const top = 1, bottom = Math.max(2, rowsCount - 2 - sprite(f).length)
            const base = top + (bottom - top) * (0.5 + 0.5 * Math.sin(f.phase))
            f.y += (base - f.y) * Math.min(1, dt * 1.5)
        }
        function esc(c) { return c === "<" ? "&lt;" : c === ">" ? "&gt;" : c === "&" ? "&amp;" : c === " " ? "&nbsp;" : c }
        function tick() {
            const P = music.pal
            const now = Date.now() / 1000
            const dt = last ? Math.min(now - last, 0.2) : 0.066
            last = now
            t += dt
            if (!fishes.length) fishes = [make(false, P["2"], P["3"]), make(true, P["1"], P["4"]), make(true, P["3"], P["7"])]
            const swim = music.playing
            for (const f of fishes) {
                step(f, dt, swim)
                if (swim && Math.random() < dt * 0.9)
                    bubbles.push({x: f.x + (f.dir > 0 ? sprite(f)[0].length : 0), y: f.y, p: Math.random() * 6, c: "°oO."[Math.floor(Math.random() * 4)]})
            }
            for (const b of bubbles) b.y -= dt * 2.5
            bubbles = bubbles.filter(b => b.y > 0.5).slice(-40)

            const grid = Array.from({length: rowsCount}, () => new Array(cols).fill(null))
            const put = (x, y, ch, col) => {
                x = Math.floor(x); y = Math.floor(y)
                if (x >= 0 && x < cols && y >= 0 && y < rowsCount && ch !== " ") grid[y][x] = [ch, col]
            }
            for (let x = 0; x < cols; x++) {
                const k = Math.sin(x * 0.45 + t * 1.6)
                put(x, 0, k > 0.2 ? "~" : k > -0.5 ? "≈" : "-", mix(P["6"], P["4"], 0.5 + 0.5 * Math.sin(x * 0.2 - t)))
            }
            for (const b of bubbles) put(b.x + Math.sin(t * 2 + b.p) * 0.8, b.y, b.c, mix(P["4"], P["1"], 0.2))
            for (const f of fishes) {
                sprite(f).forEach((row, dy) => {
                    for (let dx = 0; dx < row.length; dx++) {
                        const ch = row[dx]
                        let col = f.color
                        if (",.'`-".indexOf(ch) >= 0) col = f.accent
                        else if (ch === "º") col = P["1"]
                        else if ("<>~".indexOf(ch) >= 0 && !f.small) col = f.accent
                        put(f.x + dx, f.y + dy, ch, col)
                    }
                })
            }
            html = grid.map(row => {
                let line = "", last = null
                for (const cell of row) {
                    if (!cell) { line += "&nbsp;"; continue }
                    if (cell[1] !== last) { line += (last ? "</font>" : "") + "<font color='" + cell[1] + "'>"; last = cell[1] }
                    line += esc(cell[0])
                }
                return line + (last ? "</font>" : "")
            }).join("<br>")
        }
        Timer {
            interval: 66
            repeat: true
            running: music.active
            triggeredOnStart: true
            onTriggered: pond.tick()
            onRunningChanged: if (!running) pond.last = 0
        }
    }

    // ── mise en page ───────────────────────────────────────────────────────
    Item {
        id: content
        anchors.fill: parent
        anchors.topMargin: 13
        anchors.bottomMargin: 13
        anchors.leftMargin: 13 + music.flare
        anchors.rightMargin: 13 + music.flare
        clip: true

        Column {
            id: body
            width: music.contentWidth
            spacing: 8

            Pond { width: parent.width }
            Rule {}

            // Morceau en cours + commandes
            Item {
                width: parent.width
                height: 102
                Caption {
                    x: 6
                    width: parent.width - 12
                    height: 20
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    text: music.title ? "♪ " + music.title : "Rien en lecture"
                    opacity: music.title ? 1 : 0.55
                }
                Caption {
                    x: 6
                    y: 20
                    width: parent.width - 12
                    height: 16
                    font.pixelSize: 12
                    opacity: 0.6
                    text: music.subtitle
                }
                Item {
                    id: progress
                    x: 6
                    y: 40
                    width: parent.width - 12
                    height: 16
                    readonly property real len: music.player?.length ?? 0
                    readonly property real pos: music.player?.position ?? 0
                    Rectangle {
                        id: progressTrack
                        y: 6
                        width: parent.width - 86
                        height: 4
                        radius: 2
                        color: Qt.alpha(music.ink, 0.14)
                        Rectangle {
                            width: progress.len > 0 ? Math.min(1, progress.pos / progress.len) * parent.width : 0
                            height: parent.height
                            radius: 2
                            color: music.accent
                        }
                        Rectangle {
                            x: (progress.len > 0 ? Math.min(1, progress.pos / progress.len) * parent.width : 0) - width / 2
                            y: (parent.height - height) / 2
                            width: seek.containsMouse ? 11 : 8
                            height: width
                            radius: width / 2
                            color: music.ink
                            visible: progress.len > 0
                        }
                        MouseArea {
                            id: seek
                            anchors.fill: parent
                            anchors.topMargin: -6
                            anchors.bottomMargin: -6
                            hoverEnabled: true
                            enabled: music.player?.canSeek ?? false
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => {
                                if (music.player && progress.len > 0) {
                                    music.player.position = Math.max(0, Math.min(1, m.x / width)) * progress.len
                                    music.player.positionChanged()
                                }
                            }
                        }
                    }
                    Caption {
                        anchors.right: parent.right
                        height: parent.height
                        font.pixelSize: 11
                        opacity: 0.65
                        horizontalAlignment: Text.AlignRight
                        text: music.mmss(progress.pos) + "/" + (progress.len > 0 ? music.mmss(progress.len) : "--:--")
                    }
                }
                Row {
                    y: 60
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14
                    IconButton {
                        y: 4
                        glyph: music.iShuffle
                        on: music.player?.shuffle ?? false
                        enabled: music.playing ? (music.player?.shuffleSupported ?? false) : music.lib.tracks.length > 0
                        onClicked: {
                            if (music.playing) {
                                music.player.shuffle = !music.player.shuffle
                            } else {
                                music.run(["play-all-shuffle"])
                                music.say("Lecture aléatoire de la bibliothèque")
                            }
                        }
                    }
                    IconButton {
                        y: 4
                        glyph: music.iPrev
                        enabled: music.player?.canGoPrevious ?? false
                        onClicked: music.player.previous()
                    }
                    IconButton {
                        size: 44
                        primary: true
                        glyph: music.playing ? music.iPause : music.iPlay
                        enabled: music.player?.canTogglePlaying ?? false
                        onClicked: music.player.togglePlaying()
                    }
                    IconButton {
                        y: 4
                        glyph: music.iNext
                        enabled: music.player?.canGoNext ?? false
                        onClicked: music.player.next()
                    }
                    Item { width: 36; height: 1 }  // contrepoids : garde les commandes centrées
                }
            }

            // Le vrai cava
            Item {
                width: parent.width
                height: 36
                Row {
                    anchors.fill: parent
                    spacing: 3
                    Repeater {
                        model: 36
                        delegate: Rectangle {
                            required property int index
                            readonly property real level: Math.max(0, Math.min(1, (music.levels[index] ?? 0) / 100))
                            width: (parent.width - 35 * 3) / 36
                            height: Math.max(2, 36 * level)
                            y: parent.height - height
                            radius: width / 2
                            color: Qt.tint(music.secondary, Qt.alpha(music.accent, level))
                        }
                    }
                }
            }
            Rule {}

            // Recherche
            Rectangle {
                width: parent.width
                height: 34
                radius: 9
                color: Qt.alpha(music.ink, search.activeFocus ? 0.10 : 0.06)
                border.width: 1
                border.color: search.activeFocus ? Qt.alpha(music.accent, 0.55) : "transparent"
                Glyph {
                    width: 32
                    height: parent.height
                    text: music.iSearch
                    font.pixelSize: 14
                    opacity: 0.6
                }
                TextInput {
                    id: search
                    x: 32
                    width: parent.width - 32 - 30
                    height: parent.height
                    verticalAlignment: TextInput.AlignVCenter
                    color: music.ink
                    selectionColor: Qt.alpha(music.accent, 0.4)
                    selectedTextColor: music.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 13
                    clip: true
                    selectByMouse: true
                    onTextChanged: { music.query = text; music.expanded = ""; music.pickerFor = ""; music.toTop() }
                    Keys.onEscapePressed: { if (text) text = ""; else focus = false }
                }
                Caption {
                    x: 32
                    height: parent.height
                    visible: !search.text
                    text: "morceaux et playlists…"
                    opacity: 0.45
                }
                MouseArea {
                    anchors.fill: parent
                    z: -1
                    cursorShape: Qt.IBeamCursor
                    onClicked: search.forceActiveFocus()
                }
                IconButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    size: 24
                    glyph: music.iClose
                    visible: search.text.length > 0
                    onClicked: search.text = ""
                }
            }

            // Onglets
            Row {
                spacing: 6
                x: 2
                Repeater {
                    model: [{label: "Tracks", count: music.shownTracks.length}, {label: "Playlists", count: music.shownPlaylists.length}]
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        required property int index
                        readonly property bool selected: music.tab === index
                        width: chipText.implicitWidth + 24
                        height: 26
                        radius: 8
                        color: selected ? Qt.alpha(music.accent, 0.18) : chipArea.containsMouse ? Qt.alpha(music.ink, 0.07) : "transparent"
                        Caption {
                            id: chipText
                            anchors.centerIn: parent
                            font.pixelSize: 12
                            font.weight: chip.selected ? Font.DemiBold : Font.Medium
                            color: chip.selected ? music.accent : music.ink
                            opacity: chip.selected ? 1 : 0.65
                            text: chip.modelData.label + "  " + chip.modelData.count
                        }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                music.tab = chip.index
                                music.expanded = ""
                                music.pickerFor = ""
                                music.armed = ""
                                music.toTop()
                            }
                        }
                    }
                }
            }

            // Liste
            ListView {
                id: list
                width: parent.width
                height: 188
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: rowsModel
                ScrollBar.vertical: ScrollBar { width: 4; policy: ScrollBar.AsNeeded }

                Caption {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    font.pixelSize: 12
                    opacity: 0.55
                    text: music.lib.tracks.length || music.lib.playlists.length ? "Aucun résultat" : "Bibliothèque vide"
                }

                delegate: Item {
                    id: row
                    required property string kind
                    required property string rid
                    required property string title
                    required property string sub
                    required property string track
                    required property bool has
                    required property string color
                    readonly property var modelData: ({kind: row.kind, id: row.rid, title: row.title, sub: row.sub, track: row.track, has: row.has, color: row.color})
                    readonly property bool main: kind === "track" || kind === "pl"
                    readonly property bool isArmed: music.armed === kind + ":" + modelData.id
                    width: list.width - 6
                    height: main ? 40 : kind === "sub" ? 24 : 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        visible: row.main
                        color: hover.hovered ? Qt.alpha(music.ink, 0.07) : "transparent"
                    }
                    HoverHandler { id: hover }
                    MouseArea {
                        anchors.fill: parent
                        enabled: row.main
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (row.kind === "track") {
                                music.run(["play-track", row.modelData.id])
                                music.say("Lecture : " + row.modelData.title)
                            } else {
                                music.expanded = music.expanded === row.modelData.id ? "" : row.modelData.id
                            }
                        }
                    }

                    // Titre / ligne de playlist
                    Caption {
                        visible: row.main
                        x: 8
                        y: 3
                        width: parent.width - 16 - (hover.hovered ? actions.width : 0)
                        height: 19
                        font.weight: Font.Medium
                        text: (row.kind === "pl" ? (music.expanded === row.modelData.id ? "▾ " : "▸ ") : "") + (row.modelData.title ?? "")
                    }
                    Rectangle {
                        visible: row.kind === "pl" && row.modelData.color !== "" && !hover.hovered
                        width: 10; height: 10; radius: 5
                        x: parent.width - 20
                        y: 6
                        color: row.modelData.color || "transparent"
                        border.width: 1
                        border.color: Qt.alpha(music.ink, 0.35)
                    }
                    Caption {
                        visible: row.main
                        x: 8
                        y: 21
                        width: parent.width - 16
                        height: 15
                        font.pixelSize: 11
                        opacity: 0.55
                        text: row.isArmed ? "Cliquer encore pour supprimer" : (row.modelData.sub ?? "")
                        color: row.isArmed ? music.accent : music.ink
                    }
                    // Actions au survol
                    Row {
                        id: actions
                        visible: row.main && hover.hovered
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        IconButton {
                            size: 28
                            on: music.renameFor === row.kind + ":" + row.modelData.id
                            glyph: music.iEdit
                            onClicked: {
                                music.renameFor = row.kind + ":" + row.modelData.id
                                music.colorFor = ""
                                music.pendingTrack = ""
                                music.creating = true
                                nameField.text = row.modelData.title
                                nameField.forceActiveFocus()
                                nameField.selectAll()
                            }
                        }
                        IconButton {
                            size: 28
                            visible: row.kind === "pl"
                            on: music.colorFor === row.modelData.id
                            glyph: music.iPalette
                            onClicked: {
                                music.colorFor = row.modelData.id
                                music.renameFor = ""
                                music.pendingTrack = ""
                                music.creating = true
                                nameField.text = row.modelData.color
                                nameField.forceActiveFocus()
                                nameField.selectAll()
                            }
                        }
                        IconButton {
                            size: 28
                            visible: row.kind === "pl"
                            glyph: music.iPlay
                            onClicked: { music.run(["play-pl", row.modelData.id]); music.say("Lecture : " + row.modelData.title) }
                        }
                        IconButton {
                            size: 28
                            visible: row.kind === "pl"
                            glyph: music.iShuffle
                            onClicked: { music.run(["play-pl", row.modelData.id, "shuffle"]); music.say("Aléatoire : " + row.modelData.title) }
                        }
                        IconButton {
                            size: 28
                            visible: row.kind === "track"
                            on: music.pickerFor === row.modelData.id
                            glyph: music.iPlus
                            onClicked: { music.pickerFor = music.pickerFor === row.modelData.id ? "" : row.modelData.id }
                        }
                        IconButton {
                            size: 28
                            warn: row.isArmed
                            glyph: music.iTrash
                            onClicked: {
                                if (row.isArmed) {
                                    music.run([row.kind === "track" ? "delete-track" : "delete-pl", row.modelData.id])
                                    music.armed = ""
                                    music.say("Supprimé de la bibliothèque")
                                } else {
                                    music.armed = row.kind + ":" + row.modelData.id
                                    armTimer.restart()
                                }
                            }
                        }
                    }

                    // Titres d'une playlist dépliée
                    Caption {
                        visible: row.kind === "sub"
                        x: 22
                        width: parent.width - 30
                        height: parent.height
                        font.pixelSize: 12
                        opacity: 0.7
                        text: row.modelData.title ?? ""
                    }

                    // Sélecteur « ajouter à une playlist »
                    Rectangle {
                        visible: row.kind === "pickrow" || row.kind === "picknew"
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        radius: 7
                        color: pickArea.containsMouse ? Qt.alpha(music.ink, 0.07) : "transparent"
                        Glyph {
                            width: 26
                            height: parent.height
                            font.pixelSize: 14
                            color: music.accent
                            text: row.kind === "picknew" ? music.iPlus : row.modelData.has ? music.iCheck : ""
                        }
                        Caption {
                            x: 28
                            width: parent.width - 36
                            height: parent.height
                            font.pixelSize: 12
                            opacity: row.kind === "picknew" ? 0.85 : 0.8
                            text: row.kind === "picknew" ? "Nouvelle playlist…" : (row.modelData.title ?? "")
                        }
                        MouseArea {
                            id: pickArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (row.kind === "picknew") {
                                    music.pendingTrack = row.modelData.track
                                    music.colorFor = ""
                                    music.renameFor = ""
                                    music.creating = true
                                    nameField.forceActiveFocus()
                                } else {
                                    music.run(["toggle", row.modelData.id, row.modelData.track])
                                    music.say(row.modelData.has ? "Retiré de « " + row.modelData.title + " »" : "Ajouté à « " + row.modelData.title + " »")
                                }
                            }
                        }
                    }
                }
            }

            // Pied : création de playlist / actions globales / message
            Item {
                width: parent.width
                height: 30
                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    visible: music.creating
                    color: Qt.alpha(music.ink, 0.08)
                    border.width: 1
                    border.color: Qt.alpha(music.accent, 0.55)
                    TextInput {
                        id: nameField
                        x: 10
                        width: parent.width - 20
                        height: parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        color: music.ink
                        selectionColor: Qt.alpha(music.accent, 0.4)
                        font.family: "Adwaita Sans"
                        font.pixelSize: 13
                        clip: true
                        onAccepted: {
                            if (music.renameFor) {
                                const t = text.trim()
                                const sep = music.renameFor.indexOf(":")
                                if (t) {
                                    music.run(["rename-" + (music.renameFor.slice(0, sep) === "pl" ? "pl" : "track"), music.renameFor.slice(sep + 1), t])
                                    music.say("Renommé : " + t)
                                }
                            } else if (music.colorFor) {
                                const t = text.trim()
                                if (t === "" || /^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(t)) {
                                    music.run(["set-color", music.colorFor, t])
                                    music.say(t === "" ? "Couleur par défaut" : "Couleur enregistrée")
                                } else {
                                    music.say("Code hexa invalide (ex. #ec7a32)")
                                }
                            } else if (music.tab === 0) {
                                if (/^https?:\/\//.test(text.trim())) {
                                    music.importUrl(text.trim())
                                } else if (text.trim()) {
                                    music.say("Lien invalide")
                                }
                            } else if (text.trim()) {
                                music.run(music.pendingTrack ? ["new-pl", text, music.pendingTrack] : ["new-pl", text])
                                music.say("Playlist « " + text.trim() + " » créée")
                            }
                            text = ""
                            music.creating = false
                            music.colorFor = ""
                            music.renameFor = ""
                            music.pendingTrack = ""
                        }
                        Keys.onEscapePressed: { text = ""; music.creating = false; music.colorFor = ""; music.renameFor = ""; music.pendingTrack = ""; focus = false }
                    }
                    Caption {
                        x: 10
                        height: parent.height
                        visible: !nameField.text
                        text: music.renameFor ? "Nouveau nom, puis Entrée" : music.colorFor ? "Code hexa (#ec7a32) · vide = bleu-gris par défaut" : music.tab === 0 ? "Lien YouTube" : "Nom de la playlist, puis Entrée"
                        opacity: 0.45
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    visible: !music.creating
                    color: footArea.containsMouse ? Qt.alpha(music.ink, 0.07) : "transparent"
                    Glyph {
                        width: 28
                        height: parent.height
                        font.pixelSize: 14
                        color: music.accent
                        text: music.iPlus
                    }
                    Caption {
                        x: 30
                        width: parent.width - 36
                        height: parent.height
                        font.pixelSize: 12
                        color: music.message && !music.importing ? music.accent : music.ink
                        opacity: music.message && !music.importing ? 1 : (music.tab === 0 && music.importing ? 0.4 : 0.8)
                        text: (music.tab === 0 && music.importing) ? "Import en cours…" : music.message || (music.tab === 0 ? "Nouveau son" : "Nouvelle playlist")
                    }
                    MouseArea {
                        id: footArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !(music.tab === 0 && music.importing)
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            music.pendingTrack = ""
                            music.colorFor = ""
                            music.renameFor = ""
                            music.creating = true
                            nameField.forceActiveFocus()
                        }
                    }
                }
            }
        }
    }
}
