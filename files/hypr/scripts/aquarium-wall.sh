#!/usr/bin/env bash
# Fond d'écran « aquarium ASCII » : start | stop | toggle
# Dessiné par kitty en panneau layer-shell « background ».
# Il masque mpvpaper/hyprpaper tant qu'il tourne ; « stop » les rétablit.
DIR="$HOME/.config/hypr/scripts/aquarium"
CLASS="aquarium-wall"
VIDEO="$HOME/.local/share/wallpapers/surfer-1080p.mp4"

running() { pgrep -f -- "--app-id=$CLASS" >/dev/null; }

start() {
    running && return
    pkill -x mpvpaper 2>/dev/null; pkill -x hyprpaper 2>/dev/null
    setsid -f kitten panel --edge=background --class "$CLASS" --focus-policy=not-allowed \
        -o background_opacity=1 -o dynamic_background_opacity=no -o background=#0a0a0b \
        -o window_padding_width=0 -o tab_bar_min_tabs=99 -o cursor_trail=0 -o cursor_blink_interval=0 \
        -o font_size=11 -o remember_window_size=no \
        python3 -I "$DIR/aquarium.py" >/dev/null 2>&1
}

stop() {
    pkill -f -- "--app-id=$CLASS" 2>/dev/null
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
