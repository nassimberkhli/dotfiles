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

# Hyprland >= 0.57 : les dispatchers sont en Lua (hyprctl dispatch "hl.dsp...")
dsp() { hyprctl dispatch "$1" >/dev/null; }

if [ "$floating" != "true" ]; then
    # Centre du moniteur qui porte la fenêtre
    mon=$(jq -r '.monitor' <<<"$w")
    read -r x y <<<"$(hyprctl monitors -j | jq -r --argjson m "$mon" \
        '.[]|select(.id==$m)|"\(.x + ((.width / .scale) - 480) / 2 | floor) \(.y + ((.height / .scale) - 270) / 2 | floor)"')"
    dsp "hl.dsp.window.float({ action = 'enable', window = '$t' })"
    dsp "hl.dsp.window.resize({ x = 480, y = 270, window = '$t' })"
    dsp "hl.dsp.window.move({ x = $x, y = $y, window = '$t' })"
    dsp "hl.dsp.window.alter_zorder({ mode = 'top', window = '$t' })"
    dsp "hl.dsp.window.set_prop({ prop = 'opaque', value = 1, window = '$t' })"
    kitty_opacity 1.0
elif [ "$pinned" != "true" ]; then
    dsp "hl.dsp.window.pin({ action = 'enable', window = '$t' })"
else
    dsp "hl.dsp.window.pin({ action = 'disable', window = '$t' })"
    dsp "hl.dsp.window.float({ action = 'disable', window = '$t' })"
    dsp "hl.dsp.window.set_prop({ prop = 'opaque', value = 0, window = '$t' })"
    kitty_opacity 0.5
fi
