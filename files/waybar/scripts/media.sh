#!/usr/bin/env bash
# media.sh prev|play|next|shuffle — bouton waybar de contrôle MPD (via mpd-mpris / playerctl).
# play et shuffle suivent l'état en direct ; prev et next sont statiques.
P=(playerctl -p mpd)
j() { printf '{"text":"%s","class":"%s","tooltip":false}\n' "$1" "$2"; }
case "$1" in
  prev) j $'\U000F04AE' idle; exec sleep infinity ;;
  next) j $'\U000F04AD' idle; exec sleep infinity ;;
  play)
    j $'\U000F040A' stopped
    while true; do
      "${P[@]}" -F status 2>/dev/null | while read -r s; do
        case "$s" in
          Playing) j $'\U000F03E4' playing ;;
          Paused) j $'\U000F040A' paused ;;
          *) j $'\U000F040A' stopped ;;
        esac
      done
      sleep 2
    done ;;
  shuffle)
    j $'\U000F049D' off
    while true; do
      "${P[@]}" -F shuffle 2>/dev/null | while read -r s; do
        [ "$s" = "On" ] && j $'\U000F049D' on || j $'\U000F049D' off
      done
      sleep 2
    done ;;
esac
