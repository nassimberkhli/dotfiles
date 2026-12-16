#!/usr/bin/env bash
# Super+P : fenêtre <-> mini fenêtre flottante au-dessus des autres, qui reste
# sur son workspace. Au retour en tuile, la fenêtre reprend la taille que lui
# donne le layout (pas la taille de la mini fenêtre).
# Usage : pip-toggle.sh [adresse]   (par défaut : fenêtre active)
addr=${1:-$(hyprctl activewindow -j | jq -r '.address // empty')}
[ -n "$addr" ] || exit 0
w=$(hyprctl clients -j | jq -c --arg a "$addr" '.[]|select(.address==$a)')
[ -n "$w" ] || exit 0
t="address:$addr"

if [ "$(jq -r '.floating' <<<"$w")" = "true" ]; then
    hyprctl dispatch settiled "$t" >/dev/null
else
    pos=$(hyprctl monitors -j | jq -r '.[]|select(.focused)|"\(.x + .width - 500) \(.y + .height - 290)"')
    set -- $pos
    hyprctl --batch "dispatch setfloating $t ; dispatch resizewindowpixel exact 480 270,$t ; dispatch movewindowpixel exact $1 $2,$t ; dispatch alterzorder top,$t" >/dev/null
fi
