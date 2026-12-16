#!/usr/bin/env bash
# Module "serveur" : tooltip = conteneurs docker + ports en écoute.
esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

containers=$(docker ps --format '{{.Names}}|{{.Ports}}' 2>/dev/null)
ports=$(ss -tlnpH 2>/dev/null | awk '{
  n=split($4,a,":"); port=a[n]; proc="?";
  if (match($0,/\(\("[^"]+"/)) proc=substr($0,RSTART+3,RLENGTH-4);
  if (proc!="?" && proc!="docker-proxy" && !(port in s)) { s[port]=1; print port"|"proc }
}' | sort -n)

nc=$(printf '%s' "$containers" | grep -c .)
np=$(printf '%s' "$ports" | grep -c .)

t="<b>Docker</b> ($nc)"
if [ "$nc" -gt 0 ]; then
  while IFS='|' read -r name p; do t+=$'\n'"  $name  <span alpha='60%'>${p:-—}</span>"; done <<<"$containers"
else t+=$'\n'"  aucun conteneur"; fi
t+=$'\n\n'"<b>Ports</b> ($np)"
if [ "$np" -gt 0 ]; then
  while IFS='|' read -r port proc; do t+=$'\n'"  :$port  <span alpha='60%'>$proc</span>"; done <<<"$ports"
else t+=$'\n'"  aucun port"; fi
t+=$'\n\n'"<span alpha='50%'>clic : supprimer…</span>"

jq -cn --arg text "󰒋" --arg tip "$(printf '%s' "$t" | esc | sed -e "s/&lt;\(\/\?\)b&gt;/<\1b>/g" -e "s/&lt;span alpha='\([0-9]*\)%'&gt;/<span alpha='\1%'>/g" -e "s/&lt;\/span&gt;/<\/span>/g")" \
  --arg class "$([ $((nc+np)) -gt 0 ] && echo active || echo idle)" '{text:$text,tooltip:$tip,class:$class}'
