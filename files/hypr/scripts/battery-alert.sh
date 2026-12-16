#!/usr/bin/env bash
# Pop-up dunst quand la batterie descend à 20 % puis 10 % (sur batterie uniquement).
# Lancé par hyprland.conf (exec-once). Réarmé dès que la batterie remonte ou est branchée.
set -u
BAT=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)
[ -n "$BAT" ] || exit 0

notified=100
while true; do
    cap=$(<"$BAT/capacity")
    status=$(<"$BAT/status")

    if [ "$status" = "Discharging" ]; then
        if [ "$cap" -le 10 ] && [ "$notified" -gt 10 ]; then
            notify-send -u critical -a batterie -i battery-caution "Batterie critique : ${cap}%" "Branche le chargeur maintenant."
            notified=10
        elif [ "$cap" -le 20 ] && [ "$notified" -gt 20 ]; then
            notify-send -u normal -a batterie -i battery-low "Batterie faible : ${cap}%" "Pense à brancher le chargeur."
            notified=20
        fi
    elif [ "$cap" -gt 20 ]; then
        notified=100
    fi
    sleep 30
done
