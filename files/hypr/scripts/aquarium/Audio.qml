pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Analyse audio unique (cava en mode raw) partagée par le fond d'écran.
// bands : 32 niveaux 0..1 (graves -> aigus) ; level : énergie globale lissée ;
// bass / mid / treble : moyennes par zone ; kick : impulsion à chaque beat (retombe vite) ;
// active : vrai tant que de la musique joue (faux après ~2 s de silence).
Item {
    id: audio

    property var bands: new Array(32).fill(0)
    property real level: 0
    property real bass: 0
    property real mid: 0
    property real treble: 0
    property real kick: 0
    property bool active: false
    signal frame()
    signal beat(real strength)

    property real _bassAvg: 0
    property double _lastSound: 0

    function _avg(a, from, to) {
        var s = 0
        for (var i = from; i < to; i++) s += a[i]
        return s / (to - from)
    }

    Process {
        running: Tint.mpdPlaying          // l'analyse ne tourne que pour la musique locale (MPD)
        command: ["cava", "-p", Quickshell.shellPath("cava.conf")]
        stdout: SplitParser {
            onRead: function (line) {
                var p = line.split(";")
                if (p.length < 32) return
                var b = new Array(32)
                for (var i = 0; i < 32; i++) b[i] = Math.min(1, (parseInt(p[i]) || 0) / 1000)
                audio.bands = b
                var ba = audio._avg(b, 0, 5), mi = audio._avg(b, 5, 16), tr = audio._avg(b, 16, 32)
                var lv = audio._avg(b, 0, 32)
                audio.bass = ba; audio.mid = mi; audio.treble = tr
                audio.level = audio.level * 0.8 + lv * 0.2
                // beat : les graves dépassent nettement leur moyenne glissante
                if (ba > audio._bassAvg * 1.25 + 0.06 && audio.kick < 0.4) {
                    audio.kick = 1
                    audio.beat(Math.min(1, 0.35 + (ba - audio._bassAvg) * 3))
                }
                audio._bassAvg = audio._bassAvg * 0.92 + ba * 0.08
                audio.kick *= 0.88
                if (lv > 0.02 && Tint.mpdPlaying) { audio._lastSound = Date.now(); audio.active = true }
                audio.frame()
            }
        }
    }

    // la musique locale s'arrête (ou autre source : vidéo YouTube, etc.) : retour immédiat au halo fixe
    Connections {
        target: Tint
        function onMpdPlayingChanged() {
            if (!Tint.mpdPlaying) { audio.active = false; audio.level = 0; audio.kick = 0; audio.bands = new Array(32).fill(0) }
        }
    }

    // silence prolongé -> on repasse au halo bleu-gris et on arrête de dessiner
    Timer {
        interval: 500; running: true; repeat: true
        onTriggered: if (audio.active && Date.now() - audio._lastSound > 2000) audio.active = false
    }
}
