#!/usr/bin/env bash
# Limite la charge : coupe la recharge dès 90 %, la réautorise à 80 % ou moins.
# Cet IdeaPad n'a pas de seuil réglable : on bascule le « conservation_mode » de
# l'EC, qui interdit toute recharge (la batterie reste au niveau actuel).
set -u
CM=$(ls /sys/bus/platform/drivers/ideapad_acpi/VPC*/conservation_mode 2>/dev/null | head -n1)
BAT=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)
[ -n "$CM" ] && [ -n "$BAT" ] || { echo "conservation_mode ou batterie introuvable" >&2; exit 1; }
STOP=90
RESUME=80

while true; do
    cap=$(<"$BAT/capacity")
    cur=$(<"$CM")
    if [ "$cap" -ge "$STOP" ] && [ "$cur" != 1 ]; then
        echo 1 >"$CM"
    elif [ "$cap" -le "$RESUME" ] && [ "$cur" != 0 ]; then
        echo 0 >"$CM"
    fi
    sleep 30
done
