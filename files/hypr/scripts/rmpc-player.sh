#!/usr/bin/env bash
# Alt+P : lecteur de musique — player.py (YouTube sur MPD) sous un bassin de koï ASCII animé, avec le vrai cava en dessous.
# Fenêtre flottante, centrée et opaque (cf. règles dans hyprland.conf).
# Un second appui ferme le lecteur. Les couleurs viennent de ~/.config/color.sh.

CLASS="rmpc-player"
CONF="$HOME/.config/rmpc"

if pgrep -f "kitty .*--class $CLASS" >/dev/null; then
    pkill -f "kitty .*--class $CLASS"
    exit 0
fi

# MPD doit tourner (service utilisateur), mpd-mpris expose le lecteur à playerctl.
systemctl --user start mpd.service mpd-mpris.service 2>/dev/null

SESSION="${XDG_RUNTIME_DIR:-/tmp}/rmpc-player.session"
# cava : config dérivée de ~/.config/cava/config (que color.sh / Alt+C met à jour), en mode noncurses
# (couleurs 24 bits exactes) et limitée au dégradé COLOR_2 -> COLOR_3 (sans bleu/blanc/rose).
CAVA_CONF="${XDG_RUNTIME_DIR:-/tmp}/rmpc-cava.conf"
sed -e 's/^method = ncurses/method = noncurses/' \
    -e 's/^gradient_count = .*/gradient_count = 2/' \
    -e '/^gradient_color_[3-8] = /d' "$HOME/.config/cava/config" >"$CAVA_CONF"
CAVA_CMD="cava -p $CAVA_CONF"
cat >"$SESSION" <<SESS
layout splits
launch --title koi python3 $CONF/fish.py
launch --location=hsplit --bias=82 --title musique sh -c 'python3 $CONF/player.py; pkill -f $CONF/fish.py; pkill -f "$CAVA_CMD"'
focus
launch --location=hsplit --bias=36 --keep-focus --title cava sh -c '$CAVA_CMD'
SESS

exec kitty -o background_opacity=1 -o window_border_width=0 -o window_padding_width=4 --class "$CLASS" --title "Musique" --session "$SESSION"
