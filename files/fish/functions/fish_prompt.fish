function fish_prompt
    set -l last_status $status

    # Prompt « final » (historique) : une seule ligne discrète.
    if contains -- --final-rendering $argv
        set_color 5c5f69 # p-dim
        echo -n '  ❯ '
        set_color normal
        return
    end

    # Chemin : 3 derniers dossiers, le dernier mis en avant.
    set -l dirs (string split -n / -- $PWD)
    set -l n (count $dirs)
    set -l parent ""
    set -l leaf /
    if test $n -gt 0
        set leaf $dirs[-1]
        if test $n -gt 3
            set parent (string join / $dirs[(math $n - 2)..-2])/
        else if test $n -gt 1
            set parent (string join / $dirs[1..-2])/
        end
    end
    test "$PWD" = "$HOME"; and begin
        set parent ""
        set leaf "~"
    end

    echo
    set_color --bold eeeae2 # p-dir
    echo -n "  $parent"
    echo -n $leaf

    # Branche git, discrète
    set -l branch (command git symbolic-ref --short -q HEAD 2>/dev/null; or command git rev-parse --short HEAD 2>/dev/null)
    if test -n "$branch"
        set_color 5c5f69 # p-dim
        echo -n "  ·  "
        set_color 7692ac # p-git
        echo -n $branch
    end
    echo

    if test $last_status -ne 0
        set_color --bold d03c2a # p-err
    else
        set_color --bold ec7a32 # p-arrow
    end
    echo -n '  ❯ '
    set_color normal
end
