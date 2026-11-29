#!/usr/bin/env bash
# ==============================================================================
#  Simple Hyprland for Void Linux
#  Hyprland >= 0.55 · Lua config · runit / elogind
# ==============================================================================
#
#  Port of https://github.com/gaurav23b/simple-hyprland.
#
#  == Prerequisites ==
#  Assumes a working Void + Hyprland + SDDM install.
#  Run as your normal user (uses sudo for xbps and system files):
#
#    bash install.sh              # asks before each section
#    bash install.sh -y           # no questions
#    bash install.sh -y --kb it   # also set the keyboard layout
#
#  == Repository Path ==
#  Cloned next to this script: <script dir>/simple-hyprland
#  (e.g. hypr-void/shell/simple-hyprland when living in hypr-void/shell/).
#  Override with:  SIMPLE_HYPRLAND_DIR=/some/path bash install.sh
#
#  == Notes ==
#  Packages missing from your configured xbps repos are skipped and listed
#  at the end; the script never aborts because of a missing package.
#
# ==============================================================================

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_URL="https://github.com/gaurav23b/simple-hyprland.git"
REPO_DIR="${SIMPLE_HYPRLAND_DIR:-$SCRIPT_DIR/simple-hyprland}"
GRIMBLAST_URL="https://raw.githubusercontent.com/hyprwm/contrib/main/grimblast/grimblast"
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
        -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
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
# grim slurp wl-clipboard jq libnotify are the grimblast dependencies
install_pkgs "core tools (git, curl, jq, fonts, portals, Qt Wayland, polkit, dunst, kitty, Dolphin, Firefox, grimblast deps)" \
    git curl tar xz jq fontconfig noto-fonts-ttf noto-fonts-emoji papirus-icon-theme \
    wl-clipboard grim slurp libnotify polkit-gnome dunst kitty nano \
    dolphin dolphin-plugins kio-extras ark kdegraphics-thumbnailers ffmpegthumbs kde-cli-tools \
    firefox xdg-desktop-portal-hyprland qt5-wayland qt6-wayland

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
if ask "Install the utilities (Waybar, tofi, cliphist, wallpaper daemon, hyprpicker, hyprlock, hypridle, wlogout)?"; then
    ASSUME_SAVE=$ASSUME_YES; ASSUME_YES=1   # already confirmed as a group
    install_pkgs "Waybar, tofi, cliphist, hyprpicker, hyprlock, hypridle, wlogout" \
        Waybar tofi cliphist hyprpicker hyprlock hypridle wlogout
    install_first awww swww      # swww was renamed to awww upstream
    ASSUME_YES=$ASSUME_SAVE

    # hyprlock needs a PAM service file
    if [ ! -e /etc/pam.d/hyprlock ] && command -v hyprlock >/dev/null; then
        echo 'auth include login' | sudo tee /etc/pam.d/hyprlock >/dev/null && ok "created /etc/pam.d/hyprlock"
    fi
fi

# ---------- 4. grimblast (manual install, like the Void docs) ----------
if ask "Install grimblast to ~/.local/bin (downloaded from hyprwm/contrib)?"; then
    mkdir -p "$HOME/.local/bin"
    if curl -fL --retry 3 -o "$HOME/.local/bin/grimblast" "$GRIMBLAST_URL"; then
        chmod +x "$HOME/.local/bin/grimblast"
        ok "installed ~/.local/bin/grimblast"
    else
        warn "could not download grimblast from $GRIMBLAST_URL"
    fi
fi

# ---------- 5. fonts ----------
if ask "Install JetBrainsMono Nerd Font (used by Waybar, kitty, tofi, wlogout) to ~/.local/share/fonts?"; then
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

# ---------- 6. get the original repo (assets + unchanged configs) ----------
info "Fetching the original simple-hyprland repo into $REPO_DIR"
if [ -d "$REPO_DIR/.git" ]; then
    git -C "$REPO_DIR" pull --ff-only >/dev/null 2>&1 || warn "could not update $REPO_DIR, using what is there"
else
    git clone --depth 1 "$REPO_URL" "$REPO_DIR" || die "could not clone $REPO_URL"
fi

# ---------- 7. configs ----------
if ask "Install configs to ~/.config (existing ones are backed up with a .bak-$STAMP suffix)?"; then
    mkdir -p "$CONF/hypr" "$HOME/.local/bin"

    # Things taken from the original repo
    backup "$CONF/hypr/hyprlock.conf"
    cp "$REPO_DIR/configs/hypr/hyprlock.conf" "$CONF/hypr/"

    for d in kitty tofi dunst; do
        backup "$CONF/$d"
        cp -r "$REPO_DIR/configs/$d" "$CONF/"
    done

    backup "$CONF/waybar"
    cp -r "$REPO_DIR/configs/waybar" "$CONF/"
    backup "$CONF/wlogout"
    cp -r "$REPO_DIR/configs/wlogout" "$CONF/"

    mkdir -p "$CONF/assets"
    cp -r "$REPO_DIR/assets/backgrounds" "$CONF/assets/"
    cp -r "$REPO_DIR/assets/wlogout" "$CONF/assets/"

    # Void-specific files (Lua config split into modules, scripts, Waybar power menu)
    backup "$CONF/hypr/hyprland.lua"
    backup "$CONF/hypr/config"
    backup "$CONF/hypr/hypridle.conf"
    mkdir -p "$CONF/hypr/config" "$CONF/hypr/scripts"

    cat > "$CONF/hypr/hyprland.lua" <<'__EMBED_0__'
-- Simple Hyprland: Void Linux / Hyprland 0.55+ (Lua)
-- Entry point: each piece of the config lives in ~/.config/hypr/config/*.lua
-- After editing:  hyprctl reload   and   hyprctl configerrors
--
--   programs.lua   shared variables (terminal, launcher, wallpaper tool, ...)
--   monitors.lua   outputs
--   env.lua        environment variables
--   appearance.lua gaps, borders, blur, animations, layouts
--   input.lua      keyboard, touchpad, gestures
--   autostart.lua  programs started with Hyprland
--   keybinds.lua   ALL key bindings
--   rules.lua      window / layer rules (loaded last on purpose)

require("config.programs")
require("config.monitors")
require("config.env")
require("config.appearance")
require("config.input")
require("config.autostart")
require("config.keybinds")
require("config.rules")
__EMBED_0__

    cat > "$CONF/hypr/config/programs.lua" <<'__EMBED_1__'
-- Shared variables, returned as a table: local P = require("config.programs")
local P = {}

P.home = os.getenv("HOME")

function P.exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

function P.first_existing(paths)
    for _, p in ipairs(paths) do
        if P.exists(p) then return p end
    end
end

-- Programs
P.terminal      = "kitty"
P.fileManager   = "dolphin"
P.browser       = "firefox"
P.editor        = P.terminal .. " -e nano"
P.colorPicker   = "hyprpicker"
P.menu          = "tofi-drun -c " .. P.home .. "/.config/tofi/configA --drun-launch=true"
P.scripts       = P.home .. "/.config/hypr/scripts"

-- Wallpaper daemon: swww was renamed to awww upstream, use whichever is installed
if P.exists("/usr/bin/awww-daemon") then
    P.wp_daemon, P.wp_client = "awww-daemon", "awww"
elseif P.exists("/usr/bin/swww-daemon") then
    P.wp_daemon, P.wp_client = "swww-daemon", "swww"
end
P.wp_args       = " --transition-fps 255 --transition-type outer --transition-duration 0.8"
P.wallpaper     = P.home .. "/.config/assets/backgrounds/cat_leaves.png"
P.wallpaper_alt = P.home .. "/.config/assets/backgrounds/dark-cat-rosewater.png"

-- Polkit agent: first one found wins
P.polkit = P.first_existing({
    "/usr/libexec/polkit-gnome-authentication-agent-1",
    "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1",
    "/usr/lib/polkit-kde-authentication-agent-1",
    "/usr/libexec/hyprpolkitagent",
})

return P
__EMBED_1__

    cat > "$CONF/hypr/config/monitors.lua" <<'__EMBED_2__'
-- https://wiki.hypr.land/configuring/core/monitors/
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})
__EMBED_2__

    cat > "$CONF/hypr/config/env.lua" <<'__EMBED_3__'
local P = require("config.programs")

hl.env("PATH", P.home .. "/.local/bin:" .. (os.getenv("PATH") or "/usr/local/bin:/usr/bin"))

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
__EMBED_3__

    cat > "$CONF/hypr/config/appearance.lua" <<'__EMBED_4__'
hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 5,
        border_size = 2,
        col = {
            active_border   = "rgb(8aadf4)",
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
__EMBED_4__

    cat > "$CONF/hypr/config/input.lua" <<'__EMBED_5__'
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
__EMBED_5__

    cat > "$CONF/hypr/config/autostart.lua" <<'__EMBED_6__'
local P = require("config.programs")

hl.on("hyprland.start", function()
    -- no systemd on Void: just export the Wayland vars to dbus-activated services
    hl.exec_cmd("dbus-update-activation-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")

    -- PipeWire (wireplumber + pipewire-pulse are loaded via /etc/pipewire/pipewire.conf.d by the installer)
    hl.exec_cmd("sh -c 'pgrep -x pipewire >/dev/null || exec pipewire'")

    if P.polkit then hl.exec_cmd(P.polkit) end
    hl.exec_cmd("dunst")

    -- Waybar top status bar (includes right-side power menu button)
    hl.exec_cmd(P.scripts .. "/bars.sh start")

    if P.wp_daemon then
        hl.exec_cmd(P.wp_daemon)
        hl.exec_cmd("sh -c 'sleep 1; " .. P.wp_client .. " img " .. P.wallpaper .. P.wp_args .. "'")
    end

    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("hypridle")
end)
__EMBED_6__

    cat > "$CONF/hypr/config/keybinds.lua" <<'__EMBED_7__'
-- All key bindings live here.
local P = require("config.programs")
local mainMod = "SUPER"

-- Programs
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(P.terminal))
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd(P.browser))
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd(P.editor))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(P.fileManager))
hl.bind(mainMod .. " + Tab", hl.dsp.exec_cmd(P.menu))
-- hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("obsidian"))
-- hl.bind(mainMod .. " + .", hl.dsp.exec_cmd("jome -d | wl-copy")) -- emoji picker

-- Window management
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("hyprctl dispatch 'hl.dsp.exit()'"))
hl.bind(mainMod .. " + ALT + Space", hl.dsp.window.float({ action = "toggle" }))

-- Focus
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Resize with the keyboard
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.resize({ x =  30, y =   0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.resize({ x = -30, y =   0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.resize({ x =   0, y = -30, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.resize({ x =   0, y =  30, relative = true }), { repeating = true })

-- Move/resize with the mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Workspaces: SUPER + [1-0] switch, SUPER + SHIFT + [1-0] move the window there
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,           hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + ALT + " .. key,   hl.dsp.window.move({ workspace = i }))
end

-- Scratchpad
-- hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Scroll through workspaces
hl.bind(mainMod .. " + mouse_down",   hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",     hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + right", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + CTRL + left",  hl.dsp.focus({ workspace = "e-1" }))

-- Clipboard, colour picker, lock, power menu, bar
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("cliphist list | tofi -c ~/.config/tofi/configV | cliphist decode | wl-copy"))
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd(P.colorPicker .. " | wl-copy"))
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd(P.scripts .. "/power.sh lock"))
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd("wlogout"))
hl.bind("CTRL + ESCAPE", hl.dsp.exec_cmd(P.scripts .. "/bars.sh toggle")) -- show/hide Waybar

if P.wp_client then
    hl.bind(mainMod .. " + N", hl.dsp.exec_cmd(P.wp_client .. " img " .. P.wallpaper_alt .. P.wp_args))
end

-- Screenshots
hl.bind("Print",                     hl.dsp.exec_cmd("grimblast --notify copysave screen"))
hl.bind(mainMod .. " + Print",       hl.dsp.exec_cmd("grimblast --notify copysave active"))
hl.bind(mainMod .. " + SHIFT + S",   hl.dsp.exec_cmd("grimblast --notify copysave area"))

-- Volume, media and brightness
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("pamixer -i 5"),                { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("pamixer -d 5"),                { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("pamixer -t"),                  { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("pamixer --default-source -t"), { locked = true })
hl.bind("XF86AudioPlay",         hl.dsp.exec_cmd("playerctl play-pause"),        { locked = true })
hl.bind("XF86AudioPause",        hl.dsp.exec_cmd("playerctl play-pause"),        { locked = true })
hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),              { locked = true })
hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),          { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl s +5%"),         { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl s 5%-"),         { locked = true, repeating = true })
__EMBED_7__

    cat > "$CONF/hypr/config/rules.lua" <<'__EMBED_8__'
-- Window and layer rules. Loaded last on purpose: if a rule key is wrong on
-- your Hyprland version, everything else has already loaded.
-- Use `hyprctl clients` to find window classes.

local opacity_rules = {
    { "firefox",                                      "0.90 0.90" },
    { "Code",                                         "0.80 0.80" },
    { "code-url-handler",                             "0.80 0.80" },
    { "obsidian",                                     "0.80 0.80" },
    { "kitty",                                        "0.80 0.80" },
    { "org\\.kde\\.dolphin",                          "0.80 0.80" },
    { "org\\.kde\\.ark",                              "0.80 0.80" },
    { "nwg-look",                                     "0.80 0.80" },
    { "qt5ct",                                        "0.80 0.80" },
    { "qt6ct",                                        "0.80 0.80" },
    { "kvantummanager",                               "0.80 0.80" },
    { "pavucontrol",                                  "0.80 0.70" },
    { "blueman-manager",                              "0.80 0.70" },
    { "nm-connection-editor",                         "0.80 0.70" },
    { "polkit-gnome-authentication-agent-1",          "0.80 0.70" },
    { "org.kde.polkit-kde-authentication-agent-1",    "0.80 0.70" },
    { "org.freedesktop.impl.portal.desktop.gtk",      "0.80 0.70" },
    { "org.freedesktop.impl.portal.desktop.hyprland", "0.80 0.70" },
    { "Spotify",                                      "0.70 0.70" },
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
__EMBED_8__

    cat > "$CONF/hypr/hypridle.conf" <<'__EMBED_9__'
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
__EMBED_9__

    cat > "$CONF/hypr/scripts/dpms.sh" <<'__EMBED_10__'
#!/bin/sh
# usage: dpms.sh on|off  (Hyprland 0.55+ Lua dispatcher)
case "$1" in
    on)  action=enable ;;
    off) action=disable ;;
    *)   echo "usage: $0 on|off" >&2; exit 1 ;;
esac
exec hyprctl dispatch "hl.dsp.dpms({ action = \"$action\" })"
__EMBED_10__

    cat > "$CONF/hypr/scripts/power.sh" <<'__EMBED_11__'
#!/bin/sh
# Power menu & actions for Waybar right-side button and keybinds (Void: runit + elogind).
# usage: power.sh menu|lock|suspend|logout|reboot|poweroff
# logout, reboot and poweroff ask for confirmation with tofi.

confirm() {
    printf 'No\nSì\n' | tofi -c "$HOME/.config/tofi/configV" --prompt-text "$1 " 2>/dev/null | grep -qx 'Sì'
}

run_action() {
    case "$1" in
        lock)     pidof hyprlock >/dev/null || exec hyprlock ;;
        suspend)  loginctl suspend ;;
        logout)   confirm "Esci?"      && exec hyprctl dispatch 'hl.dsp.exit()' ;;
        reboot)   confirm "Riavvia?"   && exec loginctl reboot ;;
        poweroff) confirm "Spegni?"    && exec loginctl poweroff ;;
        *)        echo "usage: $0 menu|lock|suspend|logout|reboot|poweroff" >&2; exit 1 ;;
    esac
}

if [ "${1:-}" = "menu" ]; then
    pgrep -x tofi >/dev/null && exit 0
    choice=$(printf '  Blocca\n  Sospendi\n  Esci\n  Riavvia\n  Spegni\n' \
        | tofi -c "$HOME/.config/tofi/configV" --prompt-text "Power: " 2>/dev/null)
    case "$choice" in
        *Blocca)   run_action lock ;;
        *Sospendi) run_action suspend ;;
        *Esci)     run_action logout ;;
        *Riavvia)  run_action reboot ;;
        *Spegni)   run_action poweroff ;;
    esac
    exit 0
fi

run_action "${1:-}"
__EMBED_11__

    cat > "$CONF/hypr/scripts/bars.sh" <<'__EMBED_12__'
#!/bin/sh
# Top Waybar status bar (with integrated right-side power menu button).
# usage: bars.sh start|stop|toggle

start() {
    waybar >/dev/null 2>&1 &
}

case "$1" in
    start)  pgrep -x waybar >/dev/null || start ;;
    stop)   pkill -x waybar ;;
    toggle) if pgrep -x waybar >/dev/null; then pkill -x waybar; else start; fi ;;
    *)      echo "usage: $0 start|stop|toggle" >&2; exit 1 ;;
esac
__EMBED_12__

    cat > "$CONF/wlogout/layout" <<'__EMBED_15__'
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
__EMBED_15__


    chmod +x "$CONF/hypr/scripts/"*.sh

    # Patches on top of the original files
    [ -n "$KB_LAYOUT" ] && sed -i "s/kb_layout = \"us\"/kb_layout = \"$KB_LAYOUT\"/" "$CONF/hypr/config/input.lua"
    sed -i '/"device": "intel_backlight",/d' "$CONF/waybar/config.jsonc"
    sed -i "s/\"format\": \"[^\"]* {}\"/\"format\": \"$(printf '\xef\x8c\xae') {}\"/" "$CONF/waybar/config.jsonc"   # Void logo
    sed -i -e "s#~/.config#$CONF#g" -e 's#assets/logout/assets#assets/wlogout/assets#g' "$CONF/wlogout/style.css"

    # Add "custom/power" to the right end of Waybar and define its click menu
    awk '
    BEGIN { in_mr = 0 }
    { lines[NR] = $0 }
    END {
        last_brace = 0
        for (i = NR; i >= 1; i--) {
            if (lines[i] ~ /^[[:space:]]*\}[[:space:]]*$/) {
                last_brace = i
                break
            }
        }

        for (i = 1; i <= NR; i++) {
            line = lines[i]

            if (!in_mr && line ~ /"modules-right"[[:space:]]*:/) {
                in_mr = 1
            }
            if (in_mr && line ~ /\]/) {
                idx = index(line, "]")
                before = substr(line, 1, idx - 1)
                after  = substr(line, idx)

                need_comma = 0
                if (before ~ /[^[:space:]\[,]/) {
                    if (before !~ /,[[:space:]]*$/) need_comma = 1
                } else {
                    for (j = i - 1; j >= 1; j--) {
                        tmp = lines[j]
                        sub(/\/\/.*$/, "", tmp)
                        if (tmp ~ /[^[:space:]]/) {
                            if (tmp !~ /[\[ ,][[:space:]]*$/) need_comma = 1
                            break
                        }
                    }
                }

                if (before ~ /[^[:space:]]/) {
                    sub(/[[:space:]]*$/, "", before)
                    line = before (need_comma ? ", " : " ") "\"custom/power\"" after
                } else {
                    if (need_comma) {
                        for (j = i - 1; j >= 1; j--) {
                            tmp = out[j]
                            sub(/\/\/.*$/, "", tmp)
                            if (tmp ~ /[^[:space:]]/) {
                                if (out[j] ~ /\/\//) {
                                    cpos = index(out[j], "//")
                                    pre = substr(out[j], 1, cpos - 1)
                                    post = substr(out[j], cpos)
                                    sub(/[[:space:]]*$/, "", pre)
                                    out[j] = pre ", " post
                                } else {
                                    sub(/[[:space:]]*$/, "", out[j])
                                    out[j] = out[j] ","
                                }
                                break
                            }
                        }
                    }
                    out[++n] = "        \"custom/power\""
                }
                in_mr = 0
            }

            if (i == last_brace) {
                for (j = n; j >= 1; j--) {
                    tmp = out[j]
                    sub(/\/\/.*$/, "", tmp)
                    if (tmp ~ /[^[:space:]]/) {
                        if (tmp !~ /,[[:space:]]*$/) {
                            if (out[j] ~ /\/\//) {
                                cpos = index(out[j], "//")
                                pre = substr(out[j], 1, cpos - 1)
                                post = substr(out[j], cpos)
                                sub(/[[:space:]]*$/, "", pre)
                                out[j] = pre ", " post
                            } else {
                                sub(/[[:space:]]*$/, "", out[j])
                                out[j] = out[j] ","
                            }
                        }
                        break
                    }
                }
                out[++n] = ""
                out[++n] = "    \"custom/power\": {"
                out[++n] = "        \"format\": \"\\uf011\","
                out[++n] = "        \"tooltip\": true,"
                out[++n] = "        \"tooltip-format\": \"Power Menu\","
                out[++n] = "        \"on-click\": \"~/.config/hypr/scripts/power.sh menu\","
                out[++n] = "        \"on-click-right\": \"wlogout\""
                out[++n] = "    }"
            }

            out[++n] = line
        }

        for (i = 1; i <= n; i++) print out[i]
    }' "$CONF/waybar/config.jsonc" > "$CONF/waybar/config.jsonc.tmp" && mv "$CONF/waybar/config.jsonc.tmp" "$CONF/waybar/config.jsonc"

    cat >> "$CONF/waybar/style.css" <<'__WAYBAR_POWER_CSS__'

#custom-power {
    color: #f38ba8;
    padding: 0 12px;
    margin: 4px 6px 4px 2px;
    border-radius: 10px;
}

#custom-power:hover {
    background: #313244;
    color: #cdd6f4;
}
__WAYBAR_POWER_CSS__

    # Set Dolphin as default file manager in XDG MIME associations if available
    command -v xdg-mime >/dev/null && xdg-mime default org.kde.dolphin.desktop inode/directory 2>/dev/null || true

    ok "configs installed (Hyprland entry point: ~/.config/hypr/hyprland.lua, keybinds: ~/.config/hypr/config/keybinds.lua)"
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
  3. Keys: SUPER+Enter terminal, +W browser, +Tab launcher, +E files, +C editor, +Q close,
     +L lock, +V clipboard, +P colour picker, +ESC logout menu, CTRL+ESC show/hide Waybar.
  4. Top-right power button in Waybar: opens the power menu (lock, suspend, logout, reboot, shutdown; logout/reboot/shutdown ask for confirmation).
EOS
