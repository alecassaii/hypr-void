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
