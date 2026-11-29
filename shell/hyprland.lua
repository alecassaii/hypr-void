-- Simple Hyprland: Void Linux / Hyprland 0.55+ (Lua) port
-- Original (hyprlang, Arch): https://github.com/gaurav23b/simple-hyprland
-- Check for problems after editing with:  hyprctl configerrors

local home = os.getenv("HOME")

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

local function first_existing(paths)
    for _, p in ipairs(paths) do
        if exists(p) then return p end
    end
end

------------------
---- MONITORS ----
------------------
-- https://wiki.hypr.land/configuring/core/monitors/
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})

---------------------
---- MY PROGRAMS ----
---------------------
local terminal    = "kitty"
local fileManager = "thunar"
local browser     = "firefox"
local editor      = terminal .. " -e nano"
local menu        = "tofi-drun -c " .. home .. "/.config/tofi/configA --drun-launch=true"
local colorPicker = "hyprpicker"

-- Wallpaper daemon: swww was renamed to awww upstream, use whichever is installed
local wp_daemon, wp_client
if exists("/usr/bin/awww-daemon") then
    wp_daemon, wp_client = "awww-daemon", "awww"
elseif exists("/usr/bin/swww-daemon") then
    wp_daemon, wp_client = "swww-daemon", "swww"
end
local wp_args = " --transition-fps 255 --transition-type outer --transition-duration 0.8"
local wallpaper = home .. "/.config/assets/backgrounds/cat_leaves.png"

-- Polkit agent: first one found wins
local polkit = first_existing({
    "/usr/libexec/polkit-gnome-authentication-agent-1",
    "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1",
    "/usr/lib/polkit-kde-authentication-agent-1",
    "/usr/libexec/hyprpolkitagent",
})

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------
hl.env("PATH", home .. "/.local/bin:" .. (os.getenv("PATH") or "/usr/local/bin:/usr/bin"))

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- QT
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_STYLE_OVERRIDE", "kvantum")

-- Toolkit backends
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- XDG
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- NVIDIA users: add LIBVA_DRIVER_NAME=nvidia, GBM_BACKEND=nvidia-drm,
-- __GLX_VENDOR_LIBRARY_NAME=nvidia, NVD_BACKEND=direct with hl.env() here.

-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function()
    -- no systemd on Void: just export the Wayland vars to dbus-activated services
    hl.exec_cmd("dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")

    -- PipeWire (wireplumber + pipewire-pulse are loaded via /etc/pipewire/pipewire.conf.d by the installer)
    hl.exec_cmd("sh -c 'pgrep -x pipewire >/dev/null || exec pipewire'")

    if polkit then hl.exec_cmd(polkit) end
    hl.exec_cmd("dunst")
    hl.exec_cmd("waybar")

    if wp_daemon then
        hl.exec_cmd(wp_daemon)
        hl.exec_cmd("sh -c 'sleep 1; " .. wp_client .. " img " .. wallpaper .. wp_args .. "'")
    end

    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("hypridle")
end)

-----------------------
---- LOOK AND FEEL ----
-----------------------
hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 5,
        border_size = 2,
        col = {
            active_border   = { colors = { "rgb(8aadf4)", "rgb(24273A)", "rgb(24273A)", "rgb(8aadf4)" }, angle = 45 },
            inactive_border = "rgb(24273A)",
        },
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },

    decoration = {
        rounding = 10,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        blur = {
            enabled = true,
            size = 3,
            passes = 3,
            vibrancy = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        pseudotile = true,
        preserve_split = true,
    },

    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        vrr = 0,
    },
})

-- Animations (the "slide" set from the original)
hl.curve("wind",   { type = "bezier", points = { {0.05, 0.9},  {0.1, 1.05} } })
hl.curve("winIn",  { type = "bezier", points = { {0.1, 1.1},   {0.1, 1.1}  } })
hl.curve("winOut", { type = "bezier", points = { {0.3, -0.3},  {0, 1}      } })
hl.curve("liner",  { type = "bezier", points = { {1, 1},       {1, 1}      } })

hl.animation({ leaf = "windows",     enabled = true, speed = 6,  bezier = "wind",   style = "slide" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 6,  bezier = "winIn",  style = "slide" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 5,  bezier = "winOut", style = "slide" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 5,  bezier = "wind",   style = "slide" })
hl.animation({ leaf = "border",      enabled = true, speed = 1,  bezier = "liner" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 30, bezier = "liner",  style = "loop" })
hl.animation({ leaf = "fade",        enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 5,  bezier = "wind" })

---------------
---- INPUT ----
---------------
hl.config({
    input = {
        kb_layout = "us", -- e.g. "it", "de", "fr"
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
            natural_scroll = true,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

---------------------
---- KEYBINDINGS ----
---------------------
local mainMod = "SUPER"

-- Programs
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(browser))
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd(editor))
hl.bind(mainMod .. " + F", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd(menu))
-- hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("obsidian"))
-- hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("jome -d | wl-copy")) -- emoji picker

-- Window management
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("hyprctl dispatch 'hl.dsp.exit()'"))
hl.bind(mainMod .. " + W", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit")) -- dwindle only

-- Focus
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Workspaces: SUPER + [1-0] switch, SUPER + SHIFT + [1-0] move window
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,            hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key,    hl.dsp.window.move({ workspace = i }))
end

-- Scratchpad
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Scroll through workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with the mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Resize with the keyboard
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.resize({ x =  30, y =   0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.resize({ x = -30, y =   0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.resize({ x =   0, y = -30, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.resize({ x =   0, y =  30, relative = true }), { repeating = true })

-- Clipboard history, colour picker, lock, logout menu, toggle waybar
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("cliphist list | tofi -c ~/.config/tofi/configV | cliphist decode | wl-copy"))
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd(colorPicker .. " | wl-copy"))
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("hyprlock"))
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd("wlogout"))
hl.bind("CTRL + ESCAPE", hl.dsp.exec_cmd("pkill waybar || waybar"))

if wp_client then
    hl.bind(mainMod .. " + N", hl.dsp.exec_cmd(wp_client .. " img " .. home ..
        "/.config/assets/backgrounds/dark-cat-rosewater.png" .. wp_args))
end

-- Screenshots (grimblast; the installer provides a fallback if the package is missing)
hl.bind("Print",                    hl.dsp.exec_cmd("grimblast --notify copysave screen"))
hl.bind(mainMod .. " + Print",       hl.dsp.exec_cmd("grimblast --notify copysave active"))
hl.bind(mainMod .. " + ALT + Print", hl.dsp.exec_cmd("grimblast --notify copysave area"))

-- Volume, media and brightness
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("pamixer -i 5"),                   { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("pamixer -d 5"),                   { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("pamixer -t"),                     { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("pamixer --default-source -t"),    { locked = true })
hl.bind("XF86AudioPlay",         hl.dsp.exec_cmd("playerctl play-pause"),           { locked = true })
hl.bind("XF86AudioPause",        hl.dsp.exec_cmd("playerctl play-pause"),           { locked = true })
hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),                 { locked = true })
hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),             { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl s +5%"),            { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl s 5%-"),            { locked = true, repeating = true })

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------
-- Rules are last on purpose: if a rule key is wrong on your Hyprland version,
-- everything above has already loaded. Use `hyprctl clients` to find classes.

local opacity_rules = {
    { "firefox",                                    "0.90 0.90" },
    { "Code",                                       "0.80 0.80" },
    { "code-url-handler",                           "0.80 0.80" },
    { "obsidian",                                   "0.80 0.80" },
    { "kitty",                                      "0.80 0.80" },
    { "[Tt]hunar",                                  "0.80 0.80" },
    { "org.kde.ark",                                "0.80 0.80" },
    { "nwg-look",                                   "0.80 0.80" },
    { "qt5ct",                                      "0.80 0.80" },
    { "qt6ct",                                      "0.80 0.80" },
    { "kvantummanager",                             "0.80 0.80" },
    { "pavucontrol",                                "0.80 0.70" },
    { "blueman-manager",                            "0.80 0.70" },
    { "nm-connection-editor",                       "0.80 0.70" },
    { "polkit-gnome-authentication-agent-1",        "0.80 0.70" },
    { "org.kde.polkit-kde-authentication-agent-1",  "0.80 0.70" },
    { "org.freedesktop.impl.portal.desktop.gtk",    "0.80 0.70" },
    { "org.freedesktop.impl.portal.desktop.hyprland", "0.80 0.70" },
    { "Spotify",                                    "0.70 0.70" },
}

for i, r in ipairs(opacity_rules) do
    hl.window_rule({
        name = "simple-opacity-" .. i,
        match = { class = "^(" .. r[1] .. ")$" },
        opacity = r[2],
    })
end

local float_classes = {
    "kvantummanager", "qt5ct", "qt6ct", "nwg-look", "org.kde.ark",
    "pavucontrol", "blueman-manager", "nm-connection-editor",
    "polkit-gnome-authentication-agent-1",
    "org.kde.polkit-kde-authentication-agent-1",
}

for i, c in ipairs(float_classes) do
    hl.window_rule({
        name = "simple-float-" .. i,
        match = { class = "^(" .. c .. ")$" },
        float = true,
    })
end

-- Blur behind tofi and dunst (namespaces are "launcher" and "notifications")
hl.layer_rule({
    name = "simple-blur-tofi-dunst",
    match = { namespace = "^(launcher|notifications)$" },
    blur = true,
    ignore_alpha = 0,
})
