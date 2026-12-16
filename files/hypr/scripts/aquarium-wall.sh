#!/usr/bin/env bash
# Fond d'écran « aquarium ASCII » : start | stop | toggle
# Bassin de koï dessiné par Quickshell (aquarium/shell.qml) sur la couche « background ».
# Il masque mpvpaper/hyprpaper tant qu'il tourne ; « stop » les rétablit.
DIR="$HOME/.config/hypr/scripts/aquarium"
SHELL_QML="$DIR/shell.qml"
VIDEO="$HOME/.local/share/wallpapers/surfer-1080p.mp4"

running() { pgrep -f -- "quickshell.* $SHELL_QML" >/dev/null; }

start() {
    running && return
    pkill -x mpvpaper 2>/dev/null; pkill -x hyprpaper 2>/dev/null
    setsid -f quickshell -p "$SHELL_QML" >/dev/null 2>&1
}

stop() {
    pkill -f -- "quickshell.* $SHELL_QML" 2>/dev/null
    # rétablit le fond d'avant : vidéo sur secteur, image fixe sur batterie
    if grep -qs 1 /sys/class/power_supply/A*/online; then
        pgrep -x mpvpaper >/dev/null || mpvpaper -f -p -o "--loop --no-audio --hwdec=auto-safe --vo=gpu --really-quiet" "*" "$VIDEO"
    else
        pgrep -x hyprpaper >/dev/null || setsid -f hyprpaper >/dev/null 2>&1
    fi
}

case "${1:-toggle}" in
    start) start ;;
    stop) stop ;;
    toggle) running && stop || start ;;
esac
