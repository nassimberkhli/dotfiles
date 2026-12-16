#!/usr/bin/env bash
# Verrouille la session avec l'écran « bassin de koï » (Quickshell).
# Si Quickshell est injoignable, repli sur hyprlock : on ne reste jamais déverrouillé.
DIR="$HOME/.config/hypr/scripts/aquarium"
QML="$DIR/shell.qml"

"$HOME/.config/hypr/scripts/aquarium-wall.sh" start
for _ in $(seq 1 20); do
    if quickshell -p "$QML" ipc call lock lock >/dev/null 2>&1; then exit 0; fi
    sleep 0.25
done
pgrep -x hyprlock >/dev/null || exec hyprlock
