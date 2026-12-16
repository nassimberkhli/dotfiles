#!/usr/bin/env bash
# Menu rofi de contrôle média (Alt+P).
# - À l'ouverture : met le lecteur actif en pause.
# - Rofi tourne en mode « script » : la fenêtre reste affichée entre deux actions
#   (elle ne se ferme/rouvre plus), seule la liste est rafraîchie.
# - Pas d'OSD swayosd : on pilote playerctl directement.
# Esc ferme le menu.

SELF="$(readlink -f "$0")"
SOCK="${XDG_RUNTIME_DIR:-/tmp}/player-menu-mpv.sock"

P_PLAY="⏯  Play / Pause"
P_NEXT="⏭  Suivant"
P_PREV="⏮  Précédent"
P_STOP="⏹  Stop"
P_SHUF="⇄  Shuffle"
P_SWAP="⇆  Changer de lecteur"
P_URL="⊕  Lire une URL / playlist (mpv)"

# Lit une URL / playlist (YouTube, etc.) SANS navigateur : mpv joue en audio via
# yt-dlp et expose MPRIS (mpv-mpris), donc ce menu peut le contrôler ensuite.
play_url() {
    command -v mpv >/dev/null || { notify-send "player-menu" "mpv n'est pas installé"; return; }
    command -v yt-dlp >/dev/null ||
        notify-send "player-menu" "yt-dlp manquant : sudo pacman -S yt-dlp mpv-mpris"
    local url
    url=$(printf '' | rofi -dmenu -p "URL / playlist" \
        -mesg "YouTube, SoundCloud, fichier… (audio, sans navigateur)")
    [ -z "$url" ] && return
    pkill -f "player-menu-mpv.sock" 2>/dev/null
    setsid -f mpv --no-video --force-window=no --idle=no \
        --input-ipc-server="$SOCK" \
        --ytdl-format="bestaudio/best" \
        -- "$url" >/dev/null 2>&1
}

# Affiche l'en-tête (statut + lecteur + titre) puis les entrées.
list() {
    local status player title
    status=$(playerctl status 2>/dev/null || echo "Aucun lecteur")
    player=$(playerctl metadata --format '{{playerInstance}}' 2>/dev/null)
    title=$(playerctl metadata --format '{{ artist }} — {{ title }}' 2>/dev/null)
    [ -z "$title" ] && title="—"
    printf '\0prompt\x1f♪ %s\n' "$status"
    printf '\0message\x1f%s  [%s]\n' "$title" "${player:-aucun}"
    printf '\0no-custom\x1ftrue\n'
    printf '%s\n' "$P_PLAY" "$P_NEXT" "$P_PREV" "$P_STOP" "$P_SHUF" "$P_SWAP" "$P_URL"
}

# Mode script (rofi nous rappelle avec l'entrée choisie en $1).
if [ "${1:-}" = "--mode" ]; then
    shift
    player=$(playerctl metadata --format '{{playerInstance}}' 2>/dev/null)
    case "${1:-}" in
    "$P_PLAY") playerctl play-pause >/dev/null 2>&1 ;;
    "$P_NEXT") playerctl next >/dev/null 2>&1 ;;
    "$P_PREV") playerctl previous >/dev/null 2>&1 ;;
    "$P_STOP")
        # Firefox gère mal « Stop » (l'instance MPRIS se casse) → Pause.
        case "$player" in firefox*) playerctl pause ;; *) playerctl stop ;; esac >/dev/null 2>&1 ;;
    "$P_SHUF") playerctl shuffle Toggle >/dev/null 2>&1 ;;
    "$P_SWAP") playerctld shift >/dev/null 2>&1 ;;
    "$P_URL")
        setsid -f bash -c "'$SELF' --url" >/dev/null 2>&1
        exit 0 ;;
    esac
    sleep 0.25   # laisse le lecteur mettre son statut à jour
    list
    exit 0
fi

[ "${1:-}" = "--url" ] && { play_url; exit 0; }

# Ouverture : pause automatique, puis menu persistant.
playerctl pause >/dev/null 2>&1
exec rofi -show media -modi "media:$SELF --mode" -i -normalize-match -no-custom
