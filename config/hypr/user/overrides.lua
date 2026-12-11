-- Loaded AFTER the dms/*.lua fragments, so anything here beats DMS Settings.
-- Keep this small: each line means that DMS Settings control stops doing anything.

hl.config({
  general = {
    -- Mouse: drag a window's border or the gap next to it to resize (DMS turns this off)
    resize_on_border = true,
    -- Only the window you're in has a border (the accent); the others have none.
    col = { inactive_border = "rgba(00000000)" },
  },
  group = { col = { border_inactive = "rgba(00000000)", border_locked_inactive = "rgba(00000000)" } },
  -- The pointer stays where you left it: switching workspace (keys, scroll, swipe,
  -- overview), moving focus or changing display never warps or centres it on a window.
  -- (Overrides DMS Settings > Cursor warp options.)
  cursor = { no_warps = true, warp_on_change_workspace = 0, warp_on_toggle_special = 0, warp_on_monitor_change = 0 },
})

-- Floating windows (the Classic desktop, Super + T, shell dialogs) have no accent ring:
-- a faint hairline in the theme's outline colour, the same focused or not, gives each
-- one a clean edge on any wallpaper, and the shadow says which is in front. Tiled ones
-- keep the accent. `float` is a dynamic match: Hyprland re-applies it whenever a window
-- floats or tiles, so Super + T / L / Shift + K update it live. A floating window
-- resizes from its edge (resize_on_border + extend_border_grab_area).
do
  local line = "8b9198"
  local f = io.open(os.getenv("HOME") .. "/.cache/dms/dms-colors.json")
  if f then
    local j = f:read("*a")
    f:close()
    local mode = j:match('"mode"%s*:%s*"(%a+)"') or "dark"
    local block = j:match('"colors"%s*:%s*{.-"' .. mode .. '"%s*:%s*(%b{})') or ""
    line = block:match('"outline_variant"%s*:%s*"#(%x+)"') or line
  end
  local hairline = "rgba(" .. line .. "aa)"
  hl.window_rule({ name = "floating-no-border", match = { float = true }, border_size = 1,
    border_color = hairline .. " " .. hairline })
end
hl.config({ general = { extend_border_grab_area = 12 } })   -- an easy grab on a 1px edge

-- Tabs (Super + G groups windows into tabs): soft browser-style tabs instead of
-- Hyprland's thin solid bars. Colours follow the theme: the accent and outline that
-- DMS writes to dms/colors.lua, made translucent here.
do
  local accent, muted = "94cdf7", "8b9198"
  local f = io.open(os.getenv("HOME") .. "/.config/hypr/dms/colors.lua")
  if f then
    local s = f:read("*a")
    f:close()
    accent = s:match('groupbar%s*=%s*{%s*col%s*=%s*{%s*active%s*=%s*"rgb%((%x+)%)"') or accent
    muted = s:match('groupbar%s*=%s*{.-inactive%s*=%s*"rgb%((%x+)%)"') or muted
  end
  -- Inactive tabs are solid (a translucent tint over a busy window was hard to read):
  -- the theme's raised surface colour with its secondary text colour, from DMS's palette.
  local tab_bg, tab_text = "313539", "c1c7ce"
  f = io.open(os.getenv("HOME") .. "/.cache/dms/dms-colors.json")
  if f then
    local j = f:read("*a")
    f:close()
    local mode = j:match('"mode"%s*:%s*"(%a+)"') or "dark"
    local block = j:match('"colors"%s*:%s*{.-"' .. mode .. '"%s*:%s*(%b{})') or ""
    tab_bg = block:match('"surface_container_highest"%s*:%s*"#(%x+)"') or tab_bg
    tab_text = block:match('"on_surface_variant"%s*:%s*"#(%x+)"') or tab_text
  end
  hl.config({
    group = {
      groupbar = {
        enabled = true,
        gradients = true,            -- tab backgrounds
        height = 22,
        indicator_height = 0,        -- no underline; the tint marks the active tab
        font_family = "JetBrainsMono Nerd Font",
        font_size = 11,
        font_weight_active = "semibold",
        font_weight_inactive = "normal",
        text_padding = 10,
        gradient_rounding = 8,
        gradient_round_only_edges = false,
        gaps_in = 4,
        gaps_out = 4,
        keep_upper_gap = false,
        middle_click_close = true,   -- middle-click a tab to close it
        scrolling = true,            -- scroll over the tabs to switch
        col = {
          active = "rgba(" .. accent .. "55)",
          inactive = "rgb(" .. tab_bg .. ")",
          locked_active = "rgba(" .. accent .. "55)",
          locked_inactive = "rgb(" .. tab_bg .. ")",
        },
        text_color = "rgb(" .. accent .. ")",
        text_color_inactive = "rgb(" .. tab_text .. ")",
      },
    },
  })
end
