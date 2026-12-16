#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
#  color.sh — applique une palette unique à toute l'interface
#  (waybar, rofi, dunst, cava, kitty, fish, neovim).
#
#  Édite UNIQUEMENT la palette ci-dessous, puis lance :  ./color.sh
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

# ── Thème « aquarium » (bassin de koï : fond gris/noir, robes blanc/orange/or) ──
COLOR_BG="#0a0a0b" # fond du bassin (waybar, kitty, rofi, dunst, nvim)
COLOR_1="#eeeae2"  # blanc koï — texte / premier plan
COLOR_2="#ec7a32"  # orange koï — accent principal (prompt, nvim mode, cava, curseur)
COLOR_3="#e0b04a"  # or — secondaire (chaînes, aujourd'hui du calendrier, avertissements)
COLOR_4="#7692ac"  # bleu ardoise — accent froid (paramètres, dossiers, sélection)
COLOR_5="#d03c2a"  # rouge koï — alerte / erreur
COLOR_6="#5c5f69"  # ardoise — commentaires, texte atténué, bordures
COLOR_7="#6f9f8f"  # vert d'eau — extra (ajouts git, ANSI vert)

# ── Dossier de configuration (robuste, pas de ~ non étendu) ─────────────
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

_ansi_fg() {
    printf '38;2;%s' "$(_hex_rgb "$1")"
}

# Petit utilitaire : remplacement in-place tolérant.
# On n'utilise PAS `sed -i` car il crée un fichier temporaire DANS le dossier
# cible — ce qui échoue si le dossier appartient à root (ex: ~/.config/cava).
# Ici on écrit directement dans le fichier (temp dans /tmp), il suffit donc
# que le FICHIER soit inscriptible, pas le dossier.
_sed() { # $1 = expression sed, $2 = fichier
    if [ ! -f "$2" ]; then
        echo "  ⚠ ignoré (absent) : $2" >&2
        return 0
    fi
    if [ ! -w "$2" ]; then
        echo "  ⚠ ignoré (lecture seule, essaie: sudo chown $USER \"$2\") : $2" >&2
        return 0
    fi
    local tmp
    tmp="$(mktemp)"
    if sed "$1" "$2" >"$tmp" 2>/dev/null; then
        cat "$tmp" >"$2" # redirection -> écrit le fichier, pas le dossier
    else
        echo "  ⚠ échec sed sur : $2" >&2
    fi
    rm -f "$tmp"
    return 0
}

# Convertit #RRGGBB -> "R;G;B" (pour LS_COLORS / EZA_COLORS en 24 bits)
_hex_rgb() {
    local h=${1#\#}
    printf '%d;%d;%d' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"
}

# ── Waybar ──────────────────────────────────────────────────────────────
color_waybar() {
    local f="$CONF_DIR/waybar/colors.css"
    _sed "s|@define-color first .*|@define-color first  $COLOR_1;|" "$f"
    _sed "s|@define-color second .*|@define-color second $COLOR_3;|" "$f"
    _sed "s|@define-color third .*|@define-color third $COLOR_4;|" "$f"
    _sed "s|@define-color background .*|@define-color background $COLOR_BG;|" "$f"
    _sed "s|foreground='#[0-9A-Fa-f]\{6\}'|foreground='$COLOR_3'|" "$CONF_DIR/waybar/config.jsonc"
}

# ── Cava ────────────────────────────────────────────────────────────────
color_cava() {
    local f="$CONF_DIR/cava/config"
    _sed "s|gradient_color_1 = .*|gradient_color_1 = '$COLOR_2'|" "$f"
    _sed "s|gradient_color_2 = .*|gradient_color_2 = '$COLOR_3'|" "$f"
}

# ── Neovim ──────────────────────────────────────────────────────────────
color_nvim() {
    local f="$CONF_DIR/nvim/lua/core/palette.lua"
    [ -w "$f" ] || return 0
    cat >"$f" <<PAL
-- Généré par color.sh (color_nvim) — ne pas éditer à la main.
local M = {}

M.bg = "$COLOR_BG"
M.fg = "$COLOR_1"
M.accent = "$COLOR_2" -- orange koï
M.accent2 = "$COLOR_3" -- or
M.cold = "$COLOR_4" -- bleu ardoise
M.red = "$COLOR_5"
M.dim = "$COLOR_6" -- ardoise
M.green = "$COLOR_7" -- vert d'eau

return M
PAL
}

# ── Fish ────────────────────────────────────────────────────────────────
color_fish() {
    local theme="$CONF_DIR/fish/conf.d/fish_frozen_theme.fish"
    local prompt="$CONF_DIR/fish/functions/fish_prompt.fish"
    local extra="$CONF_DIR/fish/conf.d/fish_theme_extra.fish"

    # fish veut les couleurs SANS le '#'
    local c1=${COLOR_1#\#} c2=${COLOR_2#\#} c3=${COLOR_3#\#}
    local c4=${COLOR_4#\#} c5=${COLOR_5#\#} c6=${COLOR_6#\#} c7=${COLOR_7#\#}

    # Syntax highlighting fish : blanc = commandes, bleu = arguments,
    # or = chaînes, orange = opérateurs, ardoise = commentaires / suggestions.
    _fc() { _sed "s|^set --global $1 .*|set --global $1 $2|" "$theme"; }
    _fc fish_color_normal "$c1"
    _fc fish_color_command "--bold $c1"
    _fc fish_color_param "$c4"
    _fc fish_color_quote "$c3"
    _fc fish_color_end "$c2"
    _fc fish_color_operator "$c2"
    _fc fish_color_redirection "$c2"
    _fc fish_color_escape "$c7"
    _fc fish_color_error "$c5"
    _fc fish_color_status "$c5"
    _fc fish_color_comment "$c6"
    _fc fish_color_autosuggestion "$c6"
    _fc fish_color_cwd "$c4"
    _fc fish_color_user "$c7"
    _fc fish_color_host "$c1"
    _fc fish_color_valid_path "--underline"
    _fc fish_color_selection "$c1 --background=$c6"
    _fc fish_color_search_match "$c3 --background=$c6"
    _fc fish_color_cancel "$c6"
    _fc fish_pager_color_completion "$c1"
    _fc fish_pager_color_description "$c6"
    _fc fish_pager_color_prefix "$c2 --bold"
    _fc fish_pager_color_progress "$c6"
    _fc fish_pager_color_selected_background "--background=$c6"
    _fc fish_pager_color_selected_completion "$c1"
    _fc fish_pager_color_selected_description "$c1"
    _fc fish_pager_color_selected_prefix "$c2 --bold"

    # Prompt : ancres par commentaire
    # '# p-dim' = chemin atténué   '# p-dir' = dossier courant   '# p-git' = branche
    # '# p-arrow' = ❯ (orange)     '# p-err' = ❯ si la dernière commande a échoué
    _sed "s|set_color [-a-z]* *[0-9A-Fa-f]\{3,6\} # p-dim|set_color $c6 # p-dim|" "$prompt"
    _sed "s|set_color [-a-z]* *[0-9A-Fa-f]\{3,6\} # p-dir|set_color --bold $c1 # p-dir|" "$prompt"
    _sed "s|set_color [-a-z]* *[0-9A-Fa-f]\{3,6\} # p-git|set_color $c4 # p-git|" "$prompt"
    _sed "s|set_color [-a-z]* *[0-9A-Fa-f]\{3,6\} # p-arrow|set_color --bold $c2 # p-arrow|" "$prompt"
    _sed "s|set_color [-a-z]* *[0-9A-Fa-f]\{3,6\} # p-err|set_color --bold $c5 # p-err|" "$prompt"

    # Couleurs ls / eza
    # di = directories
    # 38;2;R;G;B = couleur foreground 24 bits
    local dir_fg file_fg white_fg
    dir_fg="1;$(_ansi_fg "$COLOR_4")"
    file_fg="$(_ansi_fg "$COLOR_1")"
    white_fg="$(_ansi_fg "$COLOR_1")"

    local listing_colors
    listing_colors="di=$dir_fg"
    listing_colors="$listing_colors:*.md=$file_fg"
    listing_colors="$listing_colors:*.markdown=$file_fg"
    listing_colors="$listing_colors:*.json=$file_fg"
    listing_colors="$listing_colors:*.js=$file_fg"
    listing_colors="$listing_colors:*.mjs=$file_fg"
    listing_colors="$listing_colors:*.cjs=$file_fg"
    listing_colors="$listing_colors:*.ts=$file_fg"
    listing_colors="$listing_colors:*.tsx=$file_fg"
    listing_colors="$listing_colors:*.jsx=$file_fg"
    listing_colors="$listing_colors:*.config.js=$file_fg"
    listing_colors="$listing_colors:*.config.ts=$file_fg"
    listing_colors="$listing_colors:*.yml=$white_fg"
    listing_colors="$listing_colors:*.yaml=$white_fg"
    listing_colors="$listing_colors:Dockerfile=$white_fg"
    listing_colors="$listing_colors:Dockerfile.*=$white_fg"
    listing_colors="$listing_colors:Makefile=$file_fg"

    # Types de fichiers : uniquement des couleurs de la palette
    local c1 c2 c3 c4 c5 c6 c7
    c1=$(_ansi_fg "$COLOR_1"); c2=$(_ansi_fg "$COLOR_2"); c3=$(_ansi_fg "$COLOR_3"); c4=$(_ansi_fg "$COLOR_4")
    c5=$(_ansi_fg "$COLOR_5"); c6=$(_ansi_fg "$COLOR_6"); c7=$(_ansi_fg "$COLOR_7")
    local ls_extra="ln=$c4:ex=1;$c7:so=$c2:pi=$c3:bd=$c3:cd=$c3:or=$c5:mi=$c5:su=$c1:sg=$c1:tw=1;$c4:ow=1;$c4:st=1;$c4"
    local eza_extra="reset:ln=$c4:ex=1;$c7:so=$c2:pi=$c3:bd=$c3:cd=$c3:or=$c5:mi=$c5:ur=$c3:uw=$c5:ux=$c7:ue=$c7:gr=$c3:gw=$c5:gx=$c7:tr=$c3:tw=$c5:tx=$c7:su=$c2:sf=$c2:xa=$c6:sn=$c7:sb=$c7:uu=$c3:un=$c6:gu=$c3:gn=$c6:da=$c4:hd=4;$c1:lc=$c5:lm=$c5:ga=$c7:gm=$c3:gd=$c5:gv=$c4:gt=$c6:xx=$c6:lp=$c6:cc=$c5:bO=4;$c1:ic=$c6:sc=$c4:df=$c7:ds=$c6"
    _sed "s|^set -gx EZA_COLORS .*|set -gx EZA_COLORS \"$listing_colors:$eza_extra\"|" "$extra"
    _sed "s|^set -gx LS_COLORS .*|set -gx LS_COLORS \"$listing_colors:$ls_extra\"|" "$extra"
}

# ── Kitty ───────────────────────────────────────────────────────────────
color_kitty() {
    local f="$CONF_DIR/kitty/kitty.conf"
    _sed "s|^[[:space:]]*cursor[[:space:]].*|cursor $COLOR_2|" "$f"
    _sed "s|^[[:space:]]*foreground[[:space:]].*|foreground $COLOR_1|" "$f"
    _sed "s|^[[:space:]]*background[[:space:]].*|background $COLOR_BG|" "$f"
    _sed "s|^[[:space:]]*selection_foreground[[:space:]].*|selection_foreground $COLOR_BG|" "$f"
    _sed "s|^[[:space:]]*selection_background[[:space:]].*|selection_background $COLOR_4|" "$f"
    _sed "s|^[[:space:]]*url_color[[:space:]].*|url_color $COLOR_4|" "$f"
    # Barre d'onglets (couleurs en dur dans tab_bar.py)
    local t="$CONF_DIR/kitty/tab_bar.py"
    _sed "s|^FG = 0x.*|FG = 0x${COLOR_1#\#}|" "$t"
    _sed "s|^ORANGE = 0x.*|ORANGE = 0x${COLOR_2#\#}|" "$t"
    _sed "s|^SLATE = 0x.*|SLATE = 0x${COLOR_6#\#}|" "$t"
    _sed "s|^RED = 0x.*|RED = 0x${COLOR_5#\#}|" "$t"
    _sed "s|^tab_bar_background .*|tab_bar_background $COLOR_BG|" "$f"
    _sed "s|^active_border_color .*|active_border_color $COLOR_2|" "$f"
    _sed "s|^inactive_border_color .*|inactive_border_color $COLOR_6|" "$f"
    # ANSI 0-15 : noir, rouge, vert d'eau, or, ardoise bleue, orange, bleu, blanc
    local -a ansi=("$COLOR_BG" "$COLOR_5" "$COLOR_7" "$COLOR_3" "$COLOR_4" "$COLOR_2" "$COLOR_4" "$COLOR_1"
        "$COLOR_6" "$COLOR_5" "$COLOR_7" "$COLOR_3" "$COLOR_4" "$COLOR_2" "$COLOR_4" "$COLOR_1")
    local i
    for i in "${!ansi[@]}"; do
        _sed "s|^[[:space:]]*color$i[[:space:]].*|color$i ${ansi[$i]}|" "$f"
    done
}

# ── Rofi (pop-up / lanceur) ─────────────────────────────────────────────
color_rofi() {
    local f="$CONF_DIR/rofi/colors.rasi"
    _sed "s|bg:.*|bg:      $COLOR_BG;|" "$f"
    _sed "s|fg:.*|fg:      $COLOR_1;|" "$f"
    _sed "s|accent:.*|accent:  $COLOR_1;|" "$f"
    _sed "s|accent2:.*|accent2: $COLOR_4;|" "$f"
    _sed "s|warn:.*|warn:    $COLOR_3;|" "$f"
    _sed "s|urgent:.*|urgent:  $COLOR_5;|" "$f"
}

# ── Dunst (notifications / alertes) ─────────────────────────────────────
# Les clés foreground/frame_color sont identiques d'une section à l'autre,
# on utilise donc awk pour réécrire selon la section [urgency_*] courante.
color_dunst() {
    local f="$CONF_DIR/dunst/dunstrc"
    [ -f "$f" ] || return 0
    local tmp
    tmp="$(mktemp)"
    awk \
        -v bg="$COLOR_BG" -v hi="$COLOR_2" \
        -v low_fg="$COLOR_6" -v low_fr="$COLOR_6" \
        -v nor_fg="$COLOR_1" -v nor_fr="$COLOR_6" \
        -v cri_fg="$COLOR_1" -v cri_fr="$COLOR_5" '
        /^\[/ { sec=$0 }
        {
            if (sec=="[global]" && $1=="highlight") { print "    highlight = \"" hi "\""; next }
            if (sec=="[urgency_low]") {
                if ($1=="background")  { print "    background = \"" bg "\"";     next }
                if ($1=="foreground")  { print "    foreground = \"" low_fg "\""; next }
                if ($1=="frame_color") { print "    frame_color = \"" low_fr "\"";next }
            } else if (sec=="[urgency_normal]") {
                if ($1=="background")  { print "    background = \"" bg "\"";     next }
                if ($1=="foreground")  { print "    foreground = \"" nor_fg "\""; next }
                if ($1=="frame_color") { print "    frame_color = \"" nor_fr "\"";next }
            } else if (sec=="[urgency_critical]") {
                if ($1=="background")  { print "    background = \"" bg "\"";     next }
                if ($1=="foreground")  { print "    foreground = \"" cri_fg "\""; next }
                if ($1=="frame_color") { print "    frame_color = \"" cri_fr "\"";next }
            }
            print
        }
    ' "$f" >"$tmp" && cat "$tmp" >"$f"
    rm -f "$tmp"
}

# ── SDDM (écran de connexion) ───────────────────────────────────────────
# Le theme.conf vit dans /usr/share (root) -> écriture via sudo. Le thème
# actif est lu via la clé Current= de /etc/sddm.conf. On ne patche que les
# 5 couleurs + 5 polices de la table ; le fond ('background') reste intact.
color_sddm() {
    local theme
    theme="$(awk -F= '/^Current=/{gsub(/[[:space:]\r]/,"",$2); print $2}' /etc/sddm.conf 2>/dev/null | head -1)"
    [ -z "$theme" ] && theme="sddm_surfer"
    local f="/usr/share/sddm/themes/$theme/theme.conf"
    [ -e "$f" ] || {
        echo "  ⚠ SDDM ignoré (theme.conf introuvable) : $f" >&2
        return 0
    }

    # ── Table à éditer : 1 ligne par élément = sa couleur + sa police ───────
    local -A SDDM=(
        [timeColor]="$COLOR_1" [timeFont]="Homoarakhn"        # l'heure
        [userColor]="$COLOR_1" [userFont]="Homoarakhn"        # nom user + session
        [passwordColor]="$COLOR_1" [passwordFont]="monospace" # mot de passe
        [errorColor]="$COLOR_5" [errorFont]="Homoarakhn"      # message d'erreur
        [fxColor]="$COLOR_1" [fxFont]="monospace"             # boutons F1/F2
        # gradient de la barre mot de passe (min -> milieu -> max)
        [barColorMin]="$COLOR_1" [barColorMid]="$COLOR_1" [barColorMax]="$COLOR_1"
    )

    # Construit les arguments sed depuis la table (aucune ligne sed à la main).
    local args=() k
    for k in "${!SDDM[@]}"; do
        args+=(-e "s|^$k=.*|$k=${SDDM[$k]}|")
    done

    if sudo sed -i "${args[@]}" "$f" 2>/dev/null; then
        echo "  ✓ SDDM ($theme) : 5 couleurs + 5 polices appliquées"
    else
        echo "  ⚠ SDDM non mis à jour (sudo requis / refusé)" >&2
    fi
    return 0
}

# ── SwayOSD (OSD volume centré) ──────────────────────────────────────────
# Gradient min -> max (color_2 → color_4 → color_3) + contour/texte palette.
color_swayosd() {
    local f="$CONF_DIR/swayosd/style.css"
    _sed "s|border: 2px solid #[0-9A-Fa-f]*;|border: 2px solid $COLOR_4;|" "$f"
    _sed "s|color: #[0-9A-Fa-f]\{6\};|color: $COLOR_1;|" "$f"
    _sed "s|background: linear-gradient(to right,[^;]*;|background: linear-gradient(to right, $COLOR_4, $COLOR_4, $COLOR_4);|" "$f"
}

# ── OSD « barres FNAF » (volume + luminosité) ───────────────────────────
# Fichier KEY=#hex relu à chaque affichage par bar-osd-daemon.py.
#   off  : barre éteinte (gris foncé fixe)
#   low/mid/high : barres allumées selon le pourcentage (1-35 / 36-65 / 66-100)
color_barosd() {
    local f="$CONF_DIR/hypr/scripts/bar-osd.colors"
    [ -d "$(dirname "$f")" ] || return 0
    cat >"$f" <<EOF
# Couleurs de l'OSD à barres — généré par color.sh (color_barosd).
# off  = barre éteinte (gris foncé)   low/mid/high = barres allumées par seuil
off=#3a3a3a
low=$COLOR_2
mid=$COLOR_3
high=$COLOR_6
fg=$COLOR_1
bg=$COLOR_BG
border=$COLOR_4
EOF
}

# ── Statusline Claude Code ──────────────────────────────────────────────
# Patche les variables C_* du script statusline.sh (valeur entre guillemets,
# commentaire préservé). Le contexte garde ses 3 seuils : color_4/6/5.
color_claude() {
    local f="$HOME/.claude/statusline.sh"
    [ -f "$f" ] || return 0
    _sed "s|^C_TEXT=\"[^\"]*\"|C_TEXT=\"$COLOR_1\"|" "$f"
    _sed "s|^C_ACCENT=\"[^\"]*\"|C_ACCENT=\"$COLOR_3\"|" "$f"
    _sed "s|^C_CTX_LOW=\"[^\"]*\"|C_CTX_LOW=\"$COLOR_4\"|" "$f"
    _sed "s|^C_CTX_MID=\"[^\"]*\"|C_CTX_MID=\"$COLOR_6\"|" "$f"
    _sed "s|^C_CTX_HIGH=\"[^\"]*\"|C_CTX_HIGH=\"$COLOR_5\"|" "$f"
}

# ── Application ─────────────────────────────────────────────────────────
color_waybar
color_cava
color_nvim
color_fish
color_kitty
color_rofi
color_dunst
color_sddm
color_swayosd
color_barosd
color_claude

# ── Rechargement à chaud (silencieux si l'appli n'est pas lancée) ───────
# NB: la syntaxe du signal pour pkill est -USR2 / -USR1 (PAS -SIGUSR2).
reload_all() {
    pkill -USR2 -x waybar 2>/dev/null || true # waybar relit tout son CSS
    pkill -USR1 -x kitty 2>/dev/null || true  # kitty recharge kitty.conf
    if command -v dunstctl >/dev/null 2>&1; then
        dunstctl reload 2>/dev/null || true # dunst relit dunstrc
    fi
    echo "  ↻ rechargé à chaud : waybar, kitty, dunst"
    # cava est un TUI : il faut le relancer toi-même dans son terminal (q puis cava).
    if pgrep -x cava >/dev/null 2>&1; then
        echo "  ⚠ cava tourne : relance-le manuellement pour voir le nouveau gradient"
    fi
}
reload_all

echo "✓ Palette appliquée : waybar, rofi, dunst, cava, kitty, fish (prompt 🕷 + dossiers), nvim, sddm."
echo "  (ouvre un nouveau shell fish pour le prompt 🕷, relance cava si utilisé ;"
echo "   les couleurs SDDM seront visibles au prochain écran de connexion)"
