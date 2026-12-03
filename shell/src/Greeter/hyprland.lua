-- The login screen's compositor: a bare Hyprland that shows Archelon Shell's login screen
-- (greeter.qml, next to the shell) and quits once it has handed over to your session. Started by
-- archelon-greeter (greetd's greeter, as the greeter user); never your own Hyprland config.

local function env(name, fallback)
  local v = os.getenv(name)
  if v == nil or v == "" then return fallback end
  return v
end

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
  -- The keyboard layout the machine was set up with (archelon-greeter reads it).
  input = {
    kb_layout = env("ARCHELON_GREETER_LAYOUT", "us"),
    kb_variant = env("ARCHELON_GREETER_VARIANT", ""),
    touchpad = { tap_to_click = true },
  },
  general = { border_size = 0, gaps_in = 0, gaps_out = 0 },
  decoration = { rounding = 0, shadow = { enabled = false }, blur = { enabled = false } },
  animations = { enabled = false },
  -- Until the login screen draws, the boot splash's own colour: no logo, no flash.
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    force_default_wallpaper = 0,
    background_color = "rgb(0b0b0c)",
    disable_watchdog_warning = true,
  },
  ecosystem = { no_update_news = true, no_donation_nag = true },
  cursor = { no_hardware_cursors = os.getenv("HYPRLAND_NO_HW_CURSOR") ~= nil },
})

-- The login screen; when it ends (you logged in, or it failed), so does this Hyprland,
-- and greetd starts your session (or archelon-greeter the text login).
hl.on("hyprland.start", function()
  local qml = env("ARCHELON_GREETER_QML", "/usr/share/archelon/shell/greeter.qml")
  local log = env("ARCHELON_GREETER_LOG", "/dev/null")
  hl.exec_cmd("sh -c 'quickshell --no-duplicate -p \"" .. qml .. "\" >\"" .. log .. "\" 2>&1; hyprctl dispatch \"hl.dsp.exit()\" >/dev/null'")
end)
