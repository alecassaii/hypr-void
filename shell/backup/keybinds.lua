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
