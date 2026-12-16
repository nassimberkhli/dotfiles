function fish_right_prompt
    # Durée de la dernière commande si > 2 s, puis l'heure, très discret.
    set -l ms $CMD_DURATION
    set_color 5c5f69 # p-dim
    if test -n "$ms"; and test $ms -ge 2000
        set -l s (math -s0 "$ms / 1000")
        if test $s -ge 60
            printf '%dm%02ds  ·  ' (math -s0 "$s / 60") (math "$s % 60")
        else
            printf '%ds  ·  ' $s
        end
    end
    date +%H:%M | string join ''
    set_color normal
end
