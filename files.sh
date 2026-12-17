#!/usr/bin/env bash

declare -A FILES

# ~/.config
FILES["hypr"]="$HOME/.config/hypr"
FILES["kitty"]="$HOME/.config/kitty"
FILES["waybar"]="$HOME/.config/waybar"
FILES["fish"]="$HOME/.config/fish"
FILES["nvim"]="$HOME/.config/nvim"
FILES["cava"]="$HOME/.config/cava"
FILES["dunst"]="$HOME/.config/dunst"
FILES["rofi"]="$HOME/.config/rofi"
FILES["swayosd"]="$HOME/.config/swayosd"
FILES["rmpc"]="$HOME/.config/rmpc"
FILES["mpd.conf"]="$HOME/.config/mpd/mpd.conf"
FILES["gtk-3.0"]="$HOME/.config/gtk-3.0"
FILES["gtk-4.0"]="$HOME/.config/gtk-4.0"
FILES["color.sh"]="$HOME/.config/color.sh"

# ~/.claude (Claude Code : statusline + réglages)
FILES["statusline.sh"]="$HOME/.claude/statusline.sh"
FILES["claude-settings.json"]="$HOME/.claude/settings.json"

# ~/.local/share
FILES["wallpapers"]="$HOME/.local/share/wallpapers"
FILES["icons-koi"]="$HOME/.local/share/icons/Koi"

# /etc
FILES["environment"]="/etc/environment"
FILES["51-disable-powersave-analog.lua"]="/etc/wireplumber/main.lua.d/51-disable-powersave-analog.lua"
FILES["51-disable-alsa-suspend.conf"]="/etc/wireplumber/wireplumber.conf.d/51-disable-alsa-suspend.conf"
FILES["51-disable-analog-suspend.conf"]="/etc/wireplumber/wireplumber.conf.d/51-disable-analog-suspend.conf"
FILES["sddm.conf"]="/etc/sddm.conf"
FILES["sddm.conf.d"]="/etc/sddm.conf.d"

# /usr/share
FILES["HOMOARAK.TTF"]="/usr/share/fonts/HOMOARAK.TTF"
FILES["sddm_spiderman"]="/usr/share/sddm/themes/sddm_spiderman"
FILES["minimal-video"]="/usr/share/sddm/themes/minimal-video"
FILES["sddm_surfer"]="/usr/share/sddm/themes/sddm_surfer"
FILES["sddm_koi"]="/usr/share/sddm/themes/sddm_koi"
FILES["backgrounds"]="/usr/share/backgrounds"
FILES["tlp.conf"]="/etc/tlp.conf"
FILES["battery-limit.sh"]="/usr/local/bin/battery-limit.sh"
FILES["battery-limit.service"]="/etc/systemd/system/battery-limit.service"

get_dest() {
    local key="$1"
    echo "${FILES[$key]}"
}
