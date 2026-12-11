-- Look and feel.
-- NOT here (DMS owns them and loads after this file, so setting them here does nothing):
--   gaps_in, gaps_out, border_size, resize_on_border, rounding, blur.passes -> dms/layout.lua
--   border / group colours                                                 -> dms/colors.lua (from wallpaper)
-- Change those in DMS Settings, or force them in user/overrides.lua.
hl.config({
  general = {
    allow_tearing = false,
    layout = "dwindle",
  },
  decoration = {
    rounding_power = 2.4,  -- squircle-ish corners rather than plain circular arcs
    dim_special = 0.45,  -- dim the desktop behind the scratchpad
    -- Unfocused windows stay opaque (see-through text is hard to read) and dim very slightly.
    active_opacity = 1.0,
    inactive_opacity = 1.0,
    dim_inactive = true,
    dim_strength = 0.06,
    -- A wide, soft shadow under the focused window; a fainter one under the rest.
    shadow = {
      enabled = true, range = 48, render_power = 3, offset = "0 12",
      color = "rgba(00000077)", color_inactive = "rgba(00000030)",
    },
    -- Frosted glass for the terminal, the shell's panels and popups.
    blur = {
      enabled = true, size = 8, noise = 0.015, contrast = 0.95, brightness = 0.85,
      vibrancy = 0.2, vibrancy_darkness = 0.2, popups = true,
    },
  },
  animations = { enabled = true, workspace_wraparound = false },  -- the row never wraps; wraparound made desktop->1 slide the wrong way
  dwindle = { preserve_split = true, force_split = 2 },  -- new windows open to the right (or below), not wherever the mouse is
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0 },
})

-- Animations: soft springs and long, gentle ease-outs. Things glide in and settle;
-- nothing bounces or snaps.
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("easeOutExpo", { type = "bezier", points = { {0.16, 1}, {0.3, 1} } })
hl.curve("quick", { type = "bezier", points = { {0.15, 0}, {0.1, 1} } })
hl.curve("linear", { type = "bezier", points = { {0, 0}, {1, 1} } })
hl.curve("soft", { type = "spring", mass = 1, stiffness = 200, damping = 26 })
hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 6, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.5, spring = "soft" })
-- A new window is just there: no pop-in.
hl.animation({ leaf = "windowsIn", enabled = false })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "easeOutQuint", style = "popin 94%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.6, bezier = "easeOutExpo" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2, bezier = "quick" })
hl.animation({ leaf = "fade", enabled = true, speed = 3, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.6, bezier = "easeOutExpo" })
-- Workspaces: a short sideways glide (matches the 3-finger left/right swipe), fast to
-- start and settling softly, so holding Super + Left/Right stays fluid.
hl.curve("glide", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1} } })
hl.curve("snap", { type = "spring", mass = 1, stiffness = 320, damping = 30 })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "glide", style = "slidefade 18%" })
-- Windows changing place (tiles re-flowing, a snap to a half, maximising, restoring):
-- a short glide that settles without bouncing. Dragging with the mouse follows the
-- pointer directly; only the jumps animate.
hl.curve("settle", { type = "spring", mass = 1, stiffness = 380, damping = 40 })   -- just past critical: no overshoot
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.6, spring = "settle" })
-- Focus dimming eases instead of popping.
hl.animation({ leaf = "fadeDim", enabled = true, speed = 2.4, bezier = "easeOutExpo" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3.4, bezier = "easeOutExpo", style = "slidefadevert 6%" })
