import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick

// Fond d'écran « bassin de koï » + écran de verrouillage, dans la même instance :
// les carpes (Sim) restent exactement les mêmes quand on verrouille.
// Lancé par ../aquarium-wall.sh ; verrouillage via ../lock.sh.
ShellRoot {
    id: root

    // ---- état partagé du verrouillage ----
    QtObject {
        id: lockState
        property bool busy: false
        property int failures: 0
        property double lockedAt: 0
        property string pending: ""
        signal failed()
        signal succeeded()

        function submit(pw) {
            if (busy || pw.length === 0) return
            busy = true
            pending = pw
            pam.start()
        }
    }

    PamContext {
        id: pam
        config: "login"
        user: Quickshell.env("USER")
        onPamMessage: { if (pam.responseRequired) pam.respond(lockState.pending) }
        onCompleted: function (result) {
            lockState.pending = ""
            lockState.busy = false
            if (result === PamResult.Success) {
                lockState.failures = 0
                lockState.succeeded()
                sessionLock.locked = false
            } else {
                lockState.failures++
                lockState.failed()
            }
        }
        onError: { lockState.pending = ""; lockState.busy = false; lockState.failed() }
    }

    // ---- fond d'écran : une fenêtre par écran, sous toutes les autres ----
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            color: "#0a0a0b"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "aquarium-wall"

            Background { running: !sessionLock.locked }
            Pond { anchors.fill: parent; running: !sessionLock.locked }
        }
    }

    // ---- verrouillage de session ----
    WlSessionLock {
        id: sessionLock
        locked: false

        WlSessionLockSurface {
            color: "#0a0a0b"
            LockScreen {
                anchors.fill: parent
                locker: lockState
            }
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void {
            if (sessionLock.locked) return
            lockState.lockedAt = Date.now()
            lockState.failures = 0
            sessionLock.locked = true
        }
        function status(): string { return sessionLock.locked ? "locked" : "unlocked" }
    }
}
