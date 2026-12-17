#!/usr/bin/env bash
# Super+P : trois états pour la fenêtre active, à chaque appui.
#   1. tuilée        -> mini fenêtre flottante, OPAQUE, au CENTRE de l'écran,
#                       au-dessus des autres ; elle reste sur son workspace.
#   2. mini fenêtre  -> ÉPINGLÉE : elle suit à l'écran quand on change de workspace.
#   3. épinglée      -> retour en tuile (taille donnée par le layout) et transparence rendue (kitty : 0.5).
# Usage : pip-toggle.sh [adresse]   (par défaut : fenêtre active)
addr=${1:-$(hyprctl activewindow -j | jq -r '.address // empty')}
[ -n "$addr" ] || exit 0
w=$(hyprctl clients -j | jq -c --arg a "$addr" '.[]|select(.address==$a)')
[ -n "$w" ] || exit 0
t="address:$addr"

floating=$(jq -r '.floating' <<<"$w")
class=$(jq -r '.class' <<<"$w")
pid=$(jq -r '.pid' <<<"$w")

# Kitty dessine lui-même son fond semi-transparent : on règle son opacité par
# remote control (le démon kitty-magic-opacity.py applique la même règle aux
# changements de workspace).
kitty_opacity() {
    [ "$class" = "kitty" ] || return 0
    kitten @ --to "unix:/tmp/kitty-$pid" set-background-opacity "$1" >/dev/null 2>&1
}
pinned=$(jq -r '.pinned' <<<"$w")

if [ "$floating" != "true" ]; then
    # Centre du moniteur qui porte la fenêtre
    mon=$(jq -r '.monitor' <<<"$w")
    read -r x y <<<"$(hyprctl monitors -j | jq -r --argjson m "$mon" \
        '.[]|select(.id==$m)|"\(.x + ((.width / .scale) - 480) / 2 | floor) \(.y + ((.height / .scale) - 270) / 2 | floor)"')"
    hyprctl --batch "dispatch setfloating $t ; dispatch resizewindowpixel exact 480 270,$t ; dispatch movewindowpixel exact $x $y,$t ; dispatch alterzorder top,$t ; dispatch setprop $t opaque 1" >/dev/null
    kitty_opacity 1.0
elif [ "$pinned" != "true" ]; then
    hyprctl dispatch pin "$t" >/dev/null
else
    hyprctl --batch "dispatch pin $t ; dispatch settiled $t ; dispatch setprop $t opaque 0" >/dev/null
    kitty_opacity 0.5
fi
