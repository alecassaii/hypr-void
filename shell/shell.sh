#!/usr/bin/env bash
# Simple Hyprland for Void Linux (Hyprland >= 0.55, Lua config, runit/elogind)
#
# Port of https://github.com/gaurav23b/simple-hyprland (Arch, hyprlang).
# Assumes a working Void + Hyprland + SDDM install. Run as your normal user
# (it uses sudo for xbps and system files):
#
#   bash install.sh          # asks before each section
#   bash install.sh -y       # no questions
#   bash install.sh -y --kb it   # also set the keyboard layout
#
# Packages that are not in your configured xbps repos are skipped and listed
# at the end; the script never aborts because of a missing package.

set -u

REPO_URL="https://github.com/gaurav23b/simple-hyprland.git"
REPO_DIR="$HOME/simple-hyprland"
CONF="$HOME/.config"
STAMP="$(date +%Y%m%d-%H%M%S)"
ASSUME_YES=0
KB_LAYOUT=""
MISSING=()
NOTES=()

while [ $# -gt 0 ]; do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        --kb) shift; KB_LAYOUT="${1:-}" ;;
        -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done

# ---------- helpers ----------
c_blue=$'\033[1;34m'; c_green=$'\033[0;32m'; c_yellow=$'\033[0;33m'; c_red=$'\033[0;31m'; c_off=$'\033[0m'
info() { printf '%s\n' "${c_blue}==>${c_off} $*"; }
ok()   { printf '%s\n' "${c_green}ok${c_off}  $*"; }
warn() { printf '%s\n' "${c_yellow}warn${c_off} $*"; }
die()  { printf '%s\n' "${c_red}error${c_off} $*" >&2; exit 1; }

ask() {
    [ "$ASSUME_YES" = 1 ] && return 0
    local a
    read -r -p "$1 [Y/n] " a
    case "$a" in [nN]*) return 1 ;; *) return 0 ;; esac
}

is_installed() { xbps-query "$1" >/dev/null 2>&1; }
is_available() { xbps-query -R "$1" >/dev/null 2>&1; }

# install_pkgs "description" pkg...
install_pkgs() {
    local desc="$1"; shift
    ask "Install $desc?" || return 0
    local todo=() p
    for p in "$@"; do
        if is_installed "$p"; then continue
        elif is_available "$p"; then todo+=("$p")
        else MISSING+=("$p"); fi
    done
    if [ ${#todo[@]} -gt 0 ]; then
        info "xbps-install ${todo[*]}"
        sudo xbps-install -y "${todo[@]}" || warn "xbps-install reported errors"
    fi
}

# install_first alt1 alt2 ...   (installs the first one that exists)
install_first() {
    local p
    for p in "$@"; do is_installed "$p" && return 0; done
    for p in "$@"; do
        if is_available "$p"; then
            sudo xbps-install -y "$p" || warn "failed to install $p"
            return 0
        fi
    done
    MISSING+=("$(IFS='|'; echo "$*")")
}

backup() {
    local t="$1"
    if [ -e "$t" ] || [ -L "$t" ]; then
        mv "$t" "$t.bak-$STAMP" && warn "backed up $t -> $t.bak-$STAMP"
    fi
}

# ---------- 0. sanity checks ----------
[ "$(id -u)" -ne 0 ] || die "run as your normal user, not root (sudo is used where needed)"
command -v sudo >/dev/null || die "sudo not found (install it, or edit this script to use doas)"
command -v xbps-install >/dev/null || die "this script is for Void Linux"

info "Simple Hyprland for Void Linux"

if command -v Hyprland >/dev/null; then
    hv="$(Hyprland --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)"
    minor="$(echo "${hv:-0.0}" | cut -d. -f2)"
    if [ "${minor:-0}" -lt 55 ]; then
        warn "Hyprland ${hv:-?} detected: the Lua config needs 0.55 or newer. Update Hyprland first."
        ask "Continue anyway?" || exit 1
    else
        ok "Hyprland $hv"
    fi
else
    warn "Hyprland is not installed (you said it was). Install it from your Hyprland xbps repo first."
    ask "Continue anyway?" || exit 1
fi

for svc in dbus elogind; do
    [ -e "/var/service/$svc" ] || NOTES+=("runit service '$svc' is not enabled: sudo ln -s /etc/sv/$svc /var/service/")
done

# ---------- 1. system update ----------
sudo xbps-install -S >/dev/null 2>&1 || warn "could not sync repos"
if ask "Update the system first (xbps-install -Su)?"; then
    sudo xbps-install -Suy || warn "system update reported errors"
fi

# ---------- 2. core packages ----------
install_pkgs "core tools (git, curl, jq, fonts, portals, Qt Wayland, polkit, dunst, kitty, Thunar, Firefox)" \
    git curl tar xz jq fontconfig noto-fonts-ttf noto-fonts-emoji papirus-icon-theme \
    wl-clipboard grim slurp libnotify polkit-gnome dunst kitty nano Thunar firefox \
    xdg-desktop-portal-hyprland qt5-wayland qt6-wayland

install_pkgs "audio and brightness (pipewire, wireplumber, pamixer, playerctl, brightnessctl)" \
    pipewire wireplumber pamixer playerctl brightnessctl

# PipeWire without systemd: let the pipewire process load wireplumber + pulse
if ask "Configure PipeWire (wireplumber + pipewire-pulse) for Void?"; then
    sudo mkdir -p /etc/pipewire/pipewire.conf.d
    for pair in \
        "/usr/share/examples/wireplumber/10-wireplumber.conf:10-wireplumber.conf" \
        "/usr/share/examples/pipewire/20-pipewire-pulse.conf:20-pipewire-pulse.conf"; do
        src="${pair%%:*}"; dst="/etc/pipewire/pipewire.conf.d/${pair##*:}"
        if [ -e "$src" ]; then sudo ln -sf "$src" "$dst"; ok "linked $dst"
        else warn "$src not found (is pipewire/wireplumber installed?)"; fi
    done
fi

if id -nG "$USER" | tr ' ' '\n' | grep -qx video; then :; else
    if ask "Add $USER to the 'video' group (brightnessctl without root)?"; then
        sudo usermod -aG video "$USER" && NOTES+=("added to 'video' group: log out and back in for it to apply")
    fi
fi

# ---------- 3. utilities ----------
if ask "Install the utilities (waybar, tofi, cliphist, wallpaper daemon, hyprpicker, hyprlock, hypridle, wlogout, grimblast)?"; then
    ASSUME_SAVE=$ASSUME_YES; ASSUME_YES=1   # already confirmed as a group
    install_pkgs "waybar, tofi, cliphist, hyprpicker, hyprlock, hypridle, wlogout, grimblast" \
        waybar tofi cliphist hyprpicker hyprlock hypridle wlogout grimblast
    install_first awww swww      # swww was renamed to awww upstream
    ASSUME_YES=$ASSUME_SAVE

    # hyprlock needs a PAM service file
    if [ ! -e /etc/pam.d/hyprlock ] && command -v hyprlock >/dev/null; then
        echo 'auth include login' | sudo tee /etc/pam.d/hyprlock >/dev/null && ok "created /etc/pam.d/hyprlock"
    fi
fi

# ---------- 4. fonts ----------
if ask "Install JetBrainsMono Nerd Font (used by waybar, kitty, tofi, wlogout) to ~/.local/share/fonts?"; then
    if fc-list 2>/dev/null | grep -qi 'JetBrainsMono Nerd'; then
        ok "JetBrainsMono Nerd Font already installed"
    else
        tmpd="$(mktemp -d)"
        if curl -fL --retry 3 -o "$tmpd/jb.tar.xz" \
            "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz"; then
            mkdir -p "$HOME/.local/share/fonts/JetBrainsMonoNerd"
            tar -xf "$tmpd/jb.tar.xz" -C "$HOME/.local/share/fonts/JetBrainsMonoNerd" \
                && fc-cache -f >/dev/null 2>&1 && ok "installed JetBrainsMono Nerd Font"
        else
            warn "font download failed; install a Nerd Font manually"
        fi
        rm -rf "$tmpd"
    fi
fi

# ---------- 5. get the original repo (assets + unchanged configs) ----------
info "Fetching the original simple-hyprland repo for assets and unchanged configs"
if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" pull --ff-only >/dev/null 2>&1 || warn "could not update $REPO_DIR, using what is there"
else
    git clone --depth 1 "$REPO_URL" "$REPO_DIR" || die "could not clone $REPO_URL"
fi

# ---------- 6. configs ----------
if ask "Install configs to ~/.config (existing ones are backed up with a .bak-$STAMP suffix)?"; then
    mkdir -p "$CONF/hypr/scripts" "$HOME/.local/bin"

    # Hyprland (Lua), hypridle, hyprlock
    backup "$CONF/hypr/hyprland.lua"
    cat > "$CONF/hypr/hyprland.lua" <<'HYPRLAND_LUA_EOF'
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
HYPRLAND_LUA_EOF
    if [ -n "$KB_LAYOUT" ]; then
        sed -i "s/kb_layout = \"us\"/kb_layout = \"$KB_LAYOUT\"/" "$CONF/hypr/hyprland.lua"
    fi

    backup "$CONF/hypr/hypridle.conf"
    cat > "$CONF/hypr/hypridle.conf" <<'HYPRIDLE_EOF'
general {
    lock_cmd = pidof hyprlock || hyprlock       # avoid starting multiple hyprlock instances
    before_sleep_cmd = loginctl lock-session    # lock before suspend
    after_sleep_cmd = ~/.config/hypr/scripts/dpms.sh on   # avoid pressing a key twice to wake the display
}

listener {
    timeout = 60                                # 1min
    on-timeout = brightnessctl -s set 5         # dim backlight (avoid 0 on OLED)
    on-resume = brightnessctl -r                # restore backlight
}

listener {
    timeout = 120                               # 2min
    on-timeout = loginctl lock-session          # lock screen
}

listener {
    timeout = 300                               # 5min
    on-timeout = ~/.config/hypr/scripts/dpms.sh off
    on-resume = ~/.config/hypr/scripts/dpms.sh on
}

listener {
    timeout = 900                               # 15min
    on-timeout = loginctl suspend               # elogind suspend
}
HYPRIDLE_EOF

    cat > "$CONF/hypr/scripts/dpms.sh" <<'DPMS_EOF'
#!/bin/sh
# usage: dpms.sh on|off  (Hyprland 0.55+ Lua dispatcher)
case "$1" in
    on)  action=enable ;;
    off) action=disable ;;
    *)   echo "usage: $0 on|off" >&2; exit 1 ;;
esac
exec hyprctl dispatch "hl.dsp.dpms({ action = \"$action\" })"
DPMS_EOF
    chmod +x "$CONF/hypr/scripts/dpms.sh"

    backup "$CONF/hypr/hyprlock.conf"
    cp "$REPO_DIR/configs/hypr/hyprlock.conf" "$CONF/hypr/"

    # Unchanged apps: kitty, tofi, dunst
    for d in kitty tofi dunst; do
        backup "$CONF/$d"
        cp -r "$REPO_DIR/configs/$d" "$CONF/"
    done

    # Waybar (+ Void tweaks: Void logo, backlight device autodetect)
    backup "$CONF/waybar"
    cp -r "$REPO_DIR/configs/waybar" "$CONF/"
    sed -i '/"device": "intel_backlight",/d' "$CONF/waybar/config.jsonc"
    sed -i "s/\"format\": \"[^\"]* {}\"/\"format\": \"$(printf '\xef\x8c\xae') {}\"/" "$CONF/waybar/config.jsonc"

    # Wlogout (+ elogind actions, fixed asset paths)
    backup "$CONF/wlogout"
    cp -r "$REPO_DIR/configs/wlogout" "$CONF/"
    cat > "$CONF/wlogout/layout" <<'WLOGOUT_EOF'
{
    "label" : "exit",
    "action" : "",
    "text" : "Exit",
    "keybind" : "h"
}
{
    "label" : "shutdown",
    "action" : "loginctl poweroff",
    "text" : "Shutdown",
    "keybind" : "s"
}
{
    "label" : "suspend",
    "action" : "loginctl suspend",
    "text" : "Suspend",
    "keybind" : "u"
}
{
    "label" : "lock",
    "action" : "hyprlock",
    "text" : "Lock",
    "keybind" : "l"
}
{
    "label" : "logout",
    "action" : "hyprctl dispatch 'hl.dsp.exit()'",
    "text" : "Logout",
    "keybind" : "e"
}
{
    "label" : "reboot",
    "action" : "loginctl reboot",
    "text" : "Reboot",
    "keybind" : "r"
}
WLOGOUT_EOF
    sed -i -e "s#~/.config#$CONF#g" -e 's#assets/logout/assets#assets/wlogout/assets#g' "$CONF/wlogout/style.css"

    # Assets (wallpapers, wlogout icons)
    mkdir -p "$CONF/assets"
    cp -r "$REPO_DIR/assets/backgrounds" "$CONF/assets/"
    cp -r "$REPO_DIR/assets/wlogout" "$CONF/assets/"

    ok "configs installed"
fi

# ---------- 7. grimblast fallback ----------
if ! command -v grimblast >/dev/null 2>&1; then
    if ask "grimblast is not installed: add a small compatible fallback script to ~/.local/bin?"; then
        mkdir -p "$HOME/.local/bin"
        cat > "$HOME/.local/bin/grimblast" <<'GRIMBLAST_EOF'
#!/bin/sh
# Minimal grimblast-compatible fallback (grim + slurp + jq + wl-clipboard).
# usage: grimblast [--notify] [--cursor] [--freeze] copy|save|copysave screen|active|area
notify=0; cursor=""
while [ $# -gt 0 ]; do
    case "$1" in
        --notify) notify=1 ;;
        --cursor) cursor="-c" ;;
        --freeze) ;;
        -*) ;;
        *) break ;;
    esac
    shift
done
action="${1:-copysave}"; target="${2:-screen}"

geom=""
case "$target" in
    area)   geom=$(slurp -d) || exit 1 ;;
    active) geom=$(hyprctl activewindow -j | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"') || exit 1 ;;
    screen) ;;
    *) echo "unknown target: $target" >&2; exit 1 ;;
esac

tmp=$(mktemp --suffix=.png)
trap 'rm -f "$tmp"' EXIT
if [ -n "$geom" ]; then grim $cursor -g "$geom" "$tmp"; else grim $cursor "$tmp"; fi || exit 1

msg=""
case "$action" in *copy*) wl-copy --type image/png < "$tmp"; msg="copied to clipboard" ;; esac
case "$action" in
    *save*)
        dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
        mkdir -p "$dir"
        file="$dir/$(date +%F_%H-%M-%S).png"
        cp "$tmp" "$file"
        msg="${msg:+$msg, }saved to $file"
        ;;
esac
[ "$notify" = 1 ] && notify-send -i "$tmp" "Screenshot" "$msg"
exit 0
GRIMBLAST_EOF
        chmod +x "$HOME/.local/bin/grimblast"
        ok "installed ~/.local/bin/grimblast (needs grim, slurp, jq, wl-clipboard, libnotify)"
    fi
fi

# ---------- 8. theming ----------
if ask "Install theming (Catppuccin Mocha GTK + Tela icons, nwg-look, qt5ct/qt6ct, Kvantum)?"; then
    install_pkgs "theming tools" nwg-look qt5ct qt6ct kvantum

    mkdir -p "$HOME/.local/share/themes" "$HOME/.local/share/icons"
    gtk_theme=""; icon_theme=""
    gtk_tar="$REPO_DIR/assets/themes/Catppuccin-Mocha.tar.xz"
    icon_tar="$REPO_DIR/assets/icons/Tela-circle-dracula.tar.xz"
    if [ -f "$gtk_tar" ]; then
        gtk_theme="$(tar -tf "$gtk_tar" | head -1 | cut -d/ -f1)"
        tar -xf "$gtk_tar" -C "$HOME/.local/share/themes" && ok "GTK theme: $gtk_theme"
    fi
    if [ -f "$icon_tar" ]; then
        icon_theme="$(tar -tf "$icon_tar" | head -1 | cut -d/ -f1)"
        tar -xf "$icon_tar" -C "$HOME/.local/share/icons" && ok "icon theme: $icon_theme"
    fi

    # Apply to GTK3/GTK4 directly, no nwg-look session needed
    if [ -n "$gtk_theme" ]; then
        for v in gtk-3.0 gtk-4.0; do
            mkdir -p "$CONF/$v"
            if [ ! -e "$CONF/$v/settings.ini" ]; then
                {
                    echo "[Settings]"
                    echo "gtk-theme-name=$gtk_theme"
                    [ -n "$icon_theme" ] && echo "gtk-icon-theme-name=$icon_theme"
                    echo "gtk-font-name=Noto Sans 10"
                    echo "gtk-application-prefer-dark-theme=1"
                } > "$CONF/$v/settings.ini"
            else
                warn "$CONF/$v/settings.ini exists, left alone (set the theme with nwg-look)"
            fi
        done
    fi

    # Kvantum Catppuccin (the original uses an AUR package): best effort from upstream
    kvtmp="$(mktemp -d)"
    if curl -fL --retry 2 -o "$kvtmp/kv.tar.gz" \
        "https://github.com/catppuccin/Kvantum/archive/refs/heads/main.tar.gz" 2>/dev/null \
        && tar -xzf "$kvtmp/kv.tar.gz" -C "$kvtmp"; then
        mkdir -p "$CONF/Kvantum"
        kvfound=0
        while IFS= read -r d; do
            cp -r "$d" "$CONF/Kvantum/" && kvfound=1
        done < <(find "$kvtmp" -type d -iname 'catppuccin-mocha-*' 2>/dev/null)
        if [ "$kvfound" = 1 ]; then
            kvname="$(ls "$CONF/Kvantum" | grep -i 'catppuccin-mocha' | grep -i blue | head -1)"
            [ -z "$kvname" ] && kvname="$(ls "$CONF/Kvantum" | grep -i 'catppuccin-mocha' | head -1)"
            printf '[General]\ntheme=%s\n' "$kvname" > "$CONF/Kvantum/kvantum.kvconfig"
            ok "Kvantum theme: $kvname"
        else
            warn "no Catppuccin Kvantum theme found upstream; pick one in kvantummanager"
        fi
    else
        warn "could not fetch the Catppuccin Kvantum theme; pick one in kvantummanager"
    fi
    rm -rf "$kvtmp"
    NOTES+=("Qt apps: run qt6ct (and qt5ct) once and set Style to kvantum / your icon theme")
fi

# ---------- summary ----------
echo
info "Done."
if [ ${#MISSING[@]} -gt 0 ]; then
    warn "not found in your xbps repos (skipped): ${MISSING[*]}"
    echo "    Hyprland-ecosystem packages (hyprlock, hypridle, hyprpicker, ...) come from your Hyprland repo;"
    echo "    check with: xbps-query -Rs hypr"
fi
for n in "${NOTES[@]:-}"; do [ -n "$n" ] && echo " - $n"; done
cat <<'EOS'

Next steps:
  1. Log out and pick the Hyprland session in SDDM (or run `hyprctl reload` inside a running session).
  2. If something looks off:  hyprctl configerrors
  3. Keys: SUPER+T terminal, +B browser, +A launcher, +F files, +C editor, +Q close,
     +L lock, +V clipboard, +P colour picker, +ESC logout menu, CTRL+ESC toggle waybar.
EOS
