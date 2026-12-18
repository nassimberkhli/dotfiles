-- Config Hyprland (Lua), convertie depuis l'ancien hyprland.conf (Hyprland >= 0.57)
-- Doc : https://wiki.hypr.land/configuring/


------------------
---- MONITORS ----
------------------

-- Dynamique : n'importe quel écran, résolution auto, mais ÉCHELLE forcée à 1 (pas de zoom)
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})
-- Réglage spécifique laptop (décommente pour forcer) :
-- hl.monitor({ output = "eDP-1", mode = "1920x1080@60", position = "0x0", scale = 1 })

hl.config({
    xwayland = {
        force_zero_scaling = true,
    },
})


---------------------
---- MY PROGRAMS ----
---------------------

local terminal    = "kitty"
local fileManager = "GTK_THEME=Adwaita:dark thunar"
local menu        = "rofi -show drun"


-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("systemctl --user start hyprland-session.target") -- active graphical-session.target -> portails (partage d'écran Discord)
    hl.exec_cmd("waybar")
    hl.exec_cmd("nm-applet")
    hl.exec_cmd("swayosd-server") -- daemon SwayOSD (mic mute, caps/num lock)
    hl.exec_cmd("python ~/.config/hypr/scripts/bar-osd-daemon.py") -- OSD « barres FNAF » (volume + luminosité)
    -- Ancien fond (hyprpaper statique) remplacé par le bassin de koï ci-dessous ; aquarium-wall.sh stop le rétablit
    -- hl.exec_cmd("hyprpaper")
    -- Fond d'écran animé : décodage GPU + auto-pause + coupé sur batterie (voir le script)
    -- hl.exec_cmd("~/.config/hypr/scripts/mpv-wallpaper.sh")
    -- Fond d'écran + écran de verrouillage : bassin de koï (Quickshell), identique au thème SDDM
    hl.exec_cmd("~/.config/hypr/scripts/aquarium-wall.sh start")
    hl.exec_cmd("~/.config/hypr/scripts/battery-alert.sh") -- pop-up batterie à 20 % et 10 %
    -- Opacité des terminaux kitty selon le workspace (opaque dans "magic", 0.5 ailleurs)
    hl.exec_cmd("~/.config/hypr/scripts/kitty-magic-opacity.py")
    -- hl.exec_cmd("~/.config/hypr/scripts/mpv-wall.sh")
    -- hl.exec_cmd("~/.config/hypr/scripts/hypr-spiderman-wall.sh")
end)


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_THEME", "Vimix-white-cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "radeonsi")


-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = 20,

        border_size = 0,

        col = {
            active_border   = { colors = {"rgba(33ccffee)", "rgba(00ff99ee)"}, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },

        resize_on_border = false,
        allow_tearing    = false,
        layout           = "dwindle",
    },

    decoration = {
        rounding       = 8,
        rounding_power = 2,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 4,
            render_power = 3,
            color        = "rgba(1a1a1aee)",
        },

        blur = {
            enabled           = true,
            size              = 7,
            passes            = 2,
            new_optimizations = true,
        },
    },

    animations = {
        enabled = true,
    },
})

-- Waybar sans flou
hl.layer_rule({
    name  = "waybar-no-blur",
    match = { namespace = "^(waybar)$" },
    blur  = false,
})

-- Rofi : apparition « waow » — zoom-in spectaculaire depuis un point (popin 1%)
-- avec décélération easeOutQuint. Identique pour le lanceur et le powermenu de la
-- waybar (même namespace layer-shell « rofi »).
hl.layer_rule({
    name      = "rofi-popin",
    match     = { namespace = "^(rofi)$" },
    animation = "popin 1%",
})

-- Courbes
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })
hl.curve("smooth",         { type = "bezier", points = { {0.45, 0},    {0.15, 1}    } })

-- Animations
hl.animation({ leaf = "global",           enabled = true, speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",           enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",          enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",     enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut",    enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 2.3,  bezier = "smooth", style = "slide" })
hl.animation({ leaf = "workspacesIn",     enabled = true, speed = 2.3,  bezier = "smooth", style = "slide" })
hl.animation({ leaf = "workspacesOut",    enabled = true, speed = 2.3,  bezier = "smooth", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.3,  bezier = "smooth", style = "slidevert" })
hl.animation({ leaf = "zoomFactor",       enabled = true, speed = 7,    bezier = "quick" })

hl.config({
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
    },
    misc = {
        allow_session_lock_restore = true, -- un nouveau locker peut reprendre la main si le précédent plante
        force_default_wallpaper    = -1,
        disable_hyprland_logo      = false,
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "fr,ara,us",
        kb_variant = ",",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,

        sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

        touchpad = {
            natural_scroll = false,
        },
    },
})

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.5,
})


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"
local scripts = "~/.config/hypr/scripts/"

hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + B", hl.dsp.window.close())
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd([[bash -c 'choice=$(printf "Non\nOui" | rofi -dmenu -i -p "Quitter Hyprland ?"); case "${choice,,}" in oui|o|yes|y) hyprctl dispatch "hl.dsp.exit()" ;; esac']]))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen_state({ internal = 3, client = 3 }))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd(scripts .. "pip-toggle.sh")) -- mini fenêtre flottante épinglée
hl.bind(mainMod .. " + S", hl.dsp.layout("togglesplit"))

-- Changer de langue du clavier (fr / ara / us)
hl.bind("ALT + SHIFT + L", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"))
hl.bind("F11", hl.dsp.exec_cmd(scripts .. "lock.sh")) -- repli sur hyprlock si Quickshell est injoignable

-- Rétroéclairage clavier : cycle off / faible / fort
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(scripts .. "kbd-backlight-cycle.sh"))

hl.bind("ALT + F", hl.dsp.exec_cmd("firefox"))
hl.bind("ALT + D", hl.dsp.exec_cmd("discord"))

-- Focus
hl.bind(mainMod .. " + h", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + l", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + k", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + j", hl.dsp.focus({ direction = "down" }))

-- Déplacer la fenêtre
hl.bind("ALT + h", hl.dsp.window.move({ direction = "left" }))
hl.bind("ALT + l", hl.dsp.window.move({ direction = "right" }))
hl.bind("ALT + k", hl.dsp.window.move({ direction = "up" }))
hl.bind("ALT + j", hl.dsp.window.move({ direction = "down" }))

-- Workspaces (touches 1 2 3 de la rangée AZERTY = code:10/11/12, puis A et Z)
hl.bind(mainMod .. " + code:10", hl.dsp.focus({ workspace = 1 }))
hl.bind(mainMod .. " + code:11", hl.dsp.focus({ workspace = 2 }))
hl.bind(mainMod .. " + code:12", hl.dsp.focus({ workspace = 3 }))
hl.bind(mainMod .. " + A",       hl.dsp.focus({ workspace = 4 }))
hl.bind(mainMod .. " + Z",       hl.dsp.focus({ workspace = 5 }))

hl.bind("ALT + code:10", hl.dsp.window.move({ workspace = 1 }))
hl.bind("ALT + code:11", hl.dsp.window.move({ workspace = 2 }))
hl.bind("ALT + code:12", hl.dsp.window.move({ workspace = 3 }))
hl.bind("ALT + A",       hl.dsp.window.move({ workspace = 4 }))
hl.bind("ALT + Z",       hl.dsp.window.move({ workspace = 5 }))

-- Workspace spécial (scratchpad)
hl.bind(mainMod .. " + V", hl.dsp.workspace.toggle_special("magic"))
hl.bind("ALT + V",         hl.dsp.window.move({ workspace = "special:magic" }))

-- Molette : parcourir les workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Capture d'écran
hl.bind("Print", hl.dsp.exec_cmd([[sh -c 'grim -g "$(slurp -d)" - | wl-copy']]))

-- Pipette
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("hyprpicker -a"))

-- Déplacer / redimensionner à la souris
hl.bind(mainMod .. " + mouse:272",         hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + SHIFT + mouse:272", hl.dsp.window.resize(), { mouse = true })

-- Volume et luminosité
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd(scripts .. "bar-osd.sh volume raise"),     { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd(scripts .. "bar-osd.sh volume lower"),     { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd(scripts .. "bar-osd.sh volume mute"),      { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(scripts .. "bar-osd.sh brightness raise"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(scripts .. "bar-osd.sh brightness lower"), { locked = true, repeating = true })
-- Mic mute conservé sur SwayOSD (simple bascule, pas de barre de niveau)
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("swayosd-client --input-volume mute-toggle"), { locked = true, repeating = true })

-- Média (playerctl)
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- Lecteur rmpc + koï (flottant, centré, opaque) et éditeur de couleurs
hl.bind("ALT + P", hl.dsp.exec_cmd(scripts .. "rmpc-player.sh"))
hl.bind("ALT + C", hl.dsp.exec_cmd("kitty -o background_opacity=1 --class color-editor --title 'Éditeur de couleurs' -e python ~/.config/waybar/scripts/coloreditor.py"))


--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- Ignorer les demandes de maximisation des applis
hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})

-- Alt+P (lecteur rmpc) et Alt+C (éditeur de couleurs), comme la mini fenêtre Super+P :
-- flottantes, au centre de l'écran, sans blur ni transparence
-- (le fond opaque de kitty est forcé au lancement : -o background_opacity=1).
hl.window_rule({
    name  = "rmpc-player",
    match = { class = "^(rmpc-player)$" },

    float    = true,
    size     = "monitor_w*0.5 monitor_h*0.7",
    min_size = "640 480",
    center   = true,
    no_blur  = true,
})

hl.window_rule({
    name  = "color-editor",
    match = { class = "^(color-editor)$" },

    float    = true,
    size     = "monitor_w*0.35 monitor_h*0.55",
    min_size = "520 420",
    center   = true,
    no_blur  = true,
})

-- Fix some dragging issues with XWayland
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})
