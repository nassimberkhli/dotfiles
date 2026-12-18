import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire

ShellRoot {
    id: root
    readonly property string directory: Quickshell.env("HOME") + "/.config/waybar/"
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") + "/waybar-mixer-"
    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    property var devices: ({})
    property bool overBar: false
    property bool shown: false
    property string module: "mixer"
    property var panelData: ({})
    property var cache: ({})
    property var prefetch: ["network", "battery", "custom-server", "custom-power"]
    readonly property bool isMusic: module === "custom-cava"
    readonly property bool generic: module !== "mixer" && module !== "clock" && !isMusic
    // 0 = rentré dans la barre, 1 = sorti : le panneau pousse depuis la barre.
    property real reveal: shown ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.shown ? 420 : 340
            easing.type: root.shown ? Easing.OutBack : Easing.InOutCubic
            easing.overshoot: 0.7
        }
    }
    // Forme de goutte : la hauteur mène, le corps s'élargit ensuite (et se resserre d'abord en rentrant).
    readonly property real grow: Math.max(0, reveal)
    readonly property real neck: 0.32 + 0.68 * Math.pow(Math.max(0, Math.min(1, reveal)), 2.2)
    property int center: 0
    property int bottom: 46
    property int monitorX: 0
    property int monitorY: 0
    readonly property bool inside: overBar || pointer.hovered || mixer.dragging || musicPanel.busy
    onInsideChanged: {
        if (inside) hide.stop()
        else hide.restart()
    }

    PwObjectTracker { objects: root.nodes }
    Timer {
        id: hide
        interval: 300
        onTriggered: if (!root.inside) {
            root.shown = false
            mixer.reset()
            musicPanel.reset()
        }
    }

    FileView {
        path: root.runtime + "hover"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const words = text().trim().split(" ")
            const parts = words.slice(1).map(Number)
            root.overBar = words.length === 5 && parts.every(Number.isFinite)
            if (root.overBar) {
                root.monitorX = parts[0]
                root.monitorY = parts[1]
                root.center = parts[2]
                root.bottom = parts[3]
                if (root.module !== words[0]) root.panelData = root.cache[words[0]] || ({})
                root.module = words[0]
                root.shown = true
            }
        }
    }

    FileView {
        id: icon
        path: root.runtime + "icon"
        printErrors: false
        property string glyph: {
            const audio = root.sink?.audio
            if (!audio || audio.muted || audio.volume === 0) return "󰖁"
            if (root.devices.outputs?.some(d => d.name === root.sink?.name && d.active && d.headset))
                return "󰋋"
            return audio.volume < 0.35 ? "󰕿" : audio.volume < 0.7 ? "󰖀" : "󰕾"
        }
        onGlyphChanged: Qt.callLater(updateIcon)
        Component.onCompleted: Qt.callLater(updateIcon)
        function updateIcon() { setText(glyph) }
    }

    FileView {
        id: theme
        path: root.directory + "colors.css"
        watchChanges: true
        onFileChanged: reload()
        property string css: ""
        onLoaded: css = text()
        function readColor(name, fallback) {
            const match = css.match(new RegExp("@define-color\\s+" + name + "\\s+(#[0-9a-fA-F]{6})"))
            return match ? match[1] : fallback
        }
    }

    Process {
        id: router
        command: ["/usr/bin/python3", "-u", root.directory + "mixer/routing.py"]
        stdinEnabled: true
        running: true
        stdout: SplitParser {
            onRead: data => { if (data.trim()) root.devices = JSON.parse(data) }
        }
        stderr: SplitParser {
            onRead: data => { if (data.trim()) console.warn("Mélangeur audio", data.trim()) }
        }
        onExited: {
            root.devices = {error: true}
            retry.restart()
        }
    }
    Process {
        id: collector
        property string asked: ""
        command: ["/usr/bin/python3", "-I", root.directory + "scripts/panel.py", asked]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text)
                    root.cache[d.name] = d
                    if (d.name === root.module) root.panelData = d
                } catch (e) {}
            }
        }
        onExited: {
            if (asked !== root.module && root.generic) refresh()
            else if (root.prefetch.length) warm()
        }
    }
    function refresh() {
        if (!generic || collector.running) return
        collector.asked = module
        collector.running = true
    }
    // Préchauffe le cache au démarrage : le premier survol s'ouvre déjà rempli.
    function warm() {
        if (collector.running || !prefetch.length) return
        collector.asked = prefetch[0]
        prefetch = prefetch.slice(1)
        collector.running = true
    }
    Component.onCompleted: warm()
    Timer {
        interval: 3000
        repeat: true
        running: root.shown && root.generic
        onTriggered: root.refresh()
    }
    onModuleChanged: refresh()
    onShownChanged: if (shown) refresh()
    Timer { id: retry; interval: 3000; onTriggered: router.running = true }

    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.x === root.monitorX && s.y === root.monitorY)
            || Quickshell.screens[0]
        anchors { top: true; left: true }
        margins.top: root.bottom
        // Les raccords concaves doivent se poser sur le bord bas *droit* de la barre :
        // marge de la barre (14) + rayon de ses coins (14) de chaque côté.
        readonly property int barInset: 28
        property real targetX: Math.max(barInset, Math.min(root.center - Math.round(implicitWidth / 2),
            (screen?.width ?? 1920) - implicitWidth - barInset))
        Behavior on targetX { enabled: root.shown && root.reveal === 1; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        margins.left: Math.round(targetX)
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "waybar-mixer"
        // Le panneau musique a un champ de recherche : il prend le clavier au clic seulement.
        WlrLayershell.keyboardFocus: root.isMusic && root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        color: "transparent"
        implicitWidth: stage.implicitWidth
        // Marge basse transparente : laisse la goutte s'étirer au-delà de sa taille au repos.
        implicitHeight: stage.implicitHeight + 16
        visible: root.shown || root.reveal > 0.002

        Item {
            anchors.fill: parent
            clip: true
            Item {
                id: clipper
                // Fenêtre découpée sur la silhouette de la goutte : le contenu se dévoile avec elle.
                readonly property real bodyW: (stage.width - 2 * 14) * root.neck
                width: Math.max(1, bodyW + 2 * Math.min(14, height / 2))
                height: Math.max(1, stage.height * root.grow)
                x: (parent.width - width) / 2
                clip: true
                HoverHandler { id: pointer }
            Item {
                id: stage
                x: -clipper.x
                width: panel.implicitWidth
                height: implicitHeight
                implicitWidth: root.module === "mixer" ? mixer.implicitWidth
                    : root.module === "clock" ? calendar.implicitWidth
                    : root.isMusic ? musicPanel.implicitWidth : info.implicitWidth
                implicitHeight: root.module === "mixer" ? mixer.implicitHeight
                    : root.module === "clock" ? calendar.implicitHeight
                    : root.isMusic ? musicPanel.implicitHeight : info.implicitHeight
                readonly property real maxHeight: Math.max(120, (panel.screen?.height ?? 768) - root.bottom - 24)
                readonly property color ink: theme.readColor("first", "#eeeae2")
                readonly property color accent: theme.readColor("second", "#e0b04a")
                readonly property color secondary: theme.readColor("third", "#7692ac")
                readonly property color back: theme.readColor("background", "#0a0a0b")

                Mixer {
                    id: mixer
                    grow: root.grow
                    neck: root.neck
                    visible: root.module === "mixer"
                    width: parent.width
                    maxHeight: stage.maxHeight
                    ink: stage.ink
                    accent: stage.accent
                    secondary: stage.secondary
                    background: stage.back
                    devices: root.devices
                    sink: root.sink
                    source: root.source
                    streams: root.nodes.filter(n => n.isStream &&
                        (n.type === PwNodeType.AudioOutStream || n.properties["media.class"] === "Stream/Output/Audio"))
                    onCommand: key => router.write(JSON.stringify(key) + "\n")
                }
                Calendar {
                    id: calendar
                    grow: root.grow
                    neck: root.neck
                    visible: root.module === "clock"
                    width: parent.width
                    maxHeight: stage.maxHeight
                    ink: stage.ink
                    accent: stage.accent
                    background: stage.back
                }
                Music {
                    id: musicPanel
                    grow: root.grow
                    neck: root.neck
                    visible: root.isMusic
                    active: root.shown && root.isMusic
                    width: parent.width
                    maxHeight: stage.maxHeight
                    ink: stage.ink
                    accent: stage.accent
                    secondary: stage.secondary
                    background: stage.back
                }
                Info {
                    id: info
                    grow: root.grow
                    neck: root.neck
                    visible: root.generic
                    width: parent.width
                    maxHeight: stage.maxHeight
                    ink: stage.ink
                    accent: stage.accent
                    background: stage.back
                    panel: root.panelData
                }
            }
            }
        }
    }
}
