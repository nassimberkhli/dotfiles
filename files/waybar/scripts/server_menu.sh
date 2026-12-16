#!/usr/bin/env bash
# Menu rofi : choisir un conteneur docker ou un port à supprimer.
items=()
while IFS='|' read -r name p; do
  [ -n "$name" ] && items+=("󰡨  $name  ${p:+($p)}")
done < <(docker ps --format '{{.Names}}|{{.Ports}}' 2>/dev/null)
while IFS='|' read -r port pid proc; do
  [ -n "$port" ] && items+=("󰒍  :$port  $proc  [pid $pid]")
done < <(ss -tlnpH 2>/dev/null | awk '{
  n=split($4,a,":"); port=a[n]; proc="?"; pid="";
  if (match($0,/\(\("[^"]+"/)) proc=substr($0,RSTART+3,RLENGTH-4);
  if (match($0,/pid=[0-9]+/)) pid=substr($0,RSTART+4,RLENGTH-4);
  if (proc!="docker-proxy" && pid!="" && !(port in s)) { s[port]=1; print port"|"pid"|"proc }
}' | sort -n)

[ ${#items[@]} -eq 0 ] && { notify-send "Serveur" "Rien à supprimer"; exit 0; }
choice=$(printf '%s\n' "${items[@]}" | rofi -dmenu -i -p "Supprimer")
[ -z "$choice" ] && exit 0

confirm=$(printf 'Non\nOui' | rofi -dmenu -i -p "Supprimer ?  ${choice:3}")
[ "${confirm,,}" = "oui" ] || exit 0

if [[ "$choice" == 󰡨* ]]; then
  name=$(awk '{print $2}' <<<"$choice")
  docker rm -f "$name" >/dev/null && notify-send "Docker" "Conteneur $name supprimé"
else
  pid=$(sed -E 's/.*\[pid ([0-9]+)\]/\1/' <<<"$choice")
  kill "$pid" && notify-send "Port" "Processus $pid arrêté"
fi
