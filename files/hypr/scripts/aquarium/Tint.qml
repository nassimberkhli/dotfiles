pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick

// Couleur du fond d'écran réactif : celle de la playlist en cours de lecture dans le panneau
// musique (champ "color" de ~/.config/rmpc/library.json, réglé par l'icône palette).
// Pas de playlist, playlist sans couleur ou musique qui ne vient pas de MPD : bleu-gris par défaut.
Item {
    id: tint

    readonly property color fallback: "#5a8aa8"
    property color color: fallback

    property string album: ""
    property var playlists: []
    readonly property var mpd: Mpris.players.values.find(p => (p.dbusName || "").indexOf("mpd") >= 0) ?? null
    readonly property bool mpdPlaying: mpd?.isPlaying ?? false

    function pick() {
        if (mpdPlaying) {
            const pl = playlists.find(p => p.title === album)
            if (pl && /^#[0-9a-fA-F]{6}$/.test(pl.color || "")) { color = pl.color; return }
        }
        color = fallback
    }
    onAlbumChanged: pick()
    onPlaylistsChanged: pick()
    onMpdPlayingChanged: pick()

    FileView {
        path: Quickshell.env("HOME") + "/.config/rmpc/library.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { tint.playlists = JSON.parse(text()).playlists || [] } catch (e) {} }
    }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/ytq-ctx.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        // le fichier contient toute la file : on n'en lit que le nom de l'album / de la playlist
        onLoaded: { const m = /"album":\s*("(?:[^"\\]|\\.)*")/.exec(text()); try { tint.album = m ? JSON.parse(m[1]) : "" } catch (e) { tint.album = "" } }
    }
}
