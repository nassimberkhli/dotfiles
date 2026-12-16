function fish_title
    # Titre d'onglet kitty : « commande · dossier » ou juste le dossier.
    set -l dir (string replace -r "^$HOME" "~" -- $PWD)
    set -l leaf (path basename $dir)
    test "$dir" = "~"; and set leaf "~"
    set -l cmd (status current-command)
    if test "$cmd" = fish; or test -z "$cmd"
        echo $leaf
    else
        echo "$cmd · $leaf"
    end
end
