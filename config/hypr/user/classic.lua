-- Floating workspaces: the Classic desktop.
--
-- A workspace either tiles its windows (you move them with the keys) or lets them float
-- where you put them, with titlebars you drag, minimise to the Dock and snapping.
--
--   Super + L            this workspace: floating or tiling (the rest stay as they are)
--   Super + Shift + K    every workspace: the Classic desktop (all floating) or Keyboard
--
-- Super + Shift + K's choice is one word in ~/.local/state/archelon/desktop-mode and lasts;
-- a workspace set apart with Super + L stays apart while it exists (an emptied workspace
-- goes away, and a new one follows the desktop again). The shell's Dock reads the mode of
-- the workspace in front from $XDG_RUNTIME_DIR/archelon-desktop-mode.
--
-- What floating means here:
--   - A window opening on a floating workspace floats from its first frame, at a size
--     that suits the screen, in the middle; the next one opens a step lower and to the
--     right, so they never hide each other exactly. Dialogs keep their own size.
--   - Turning a busy workspace to floating keeps its arrangement: each window comes away
--     from where it was tiled, drawn in a little and lowered to leave room for its
--     titlebar. A window that had (nearly) the whole screen gets the opening size instead.
--   - Each window remembers its floating size and place when its workspace tiles again,
--     and gets exactly that back the next time it floats: switching back and forth
--     changes nothing.
--   - Turning it back tiles only what floating floated. A dialog, or a window floated with
--     Super + T, still floats. Each window carries that on itself (a tag), so it survives
--     a config reload and follows the window to another workspace.
--   - A window carried onto a floating workspace floats; carried onto a tiled one, it
--     tiles again. One opening beside a maximised window brings that back to its size.
--   - Every floating window, on any workspace, has a titlebar: close, maximise and
--     minimise. Apps that draw their own titlebar (Chrome, GTK/GNOME, COSMIC, Electron,
--     Tauri) keep theirs, detected from what each window asks Hyprland for. The bars are
--     hyprbars, built for the installed Hyprland by `archelon-titlebars`; until that is
--     done (or if it can't be), drag with Super + left mouse.
local M = {}

local HOME = os.getenv("HOME") or ""
local STATE_DIR = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/archelon"
local RUN = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
M.STATE = STATE_DIR .. "/desktop-mode"                 -- "classic" or "keyboard": every workspace
M.MODES = RUN .. "/archelon-workspace-modes"           -- "<id> floating|tiling": set apart with Super + L
M.CURRENT = RUN .. "/archelon-desktop-mode"            -- the workspace in front, for the shell
M.GEOMETRY = RUN .. "/archelon-float-geometry"         -- "<address> x y w h": each window's floating place
M.MINIMIZED = "special:minimized"

M.TAG_FLOATED = "archelon-floated"   -- floated by its workspace: tiled again when that ends
M.TAG_OPENED = "archelon-opened"     -- floated by the opening rule (becomes TAG_FLOATED)
M.TITLEBAR = 34                      -- hyprbars' bar_height below
M.OPEN_W = "min(1100,monitor_w*0.64)"
M.OPEN_H = "min(760,monitor_h*0.68)"
M.STEP = 40                          -- one step of the cascade: clears a titlebar
M.STEPS = 4                          -- then back to the middle
M.INSET = 10                         -- a tiled window coming away, drawn in by this much
M.WHOLE = 0.8                        -- wider and taller than this share: it had the screen
M.FIT_GAP = 8

-- Which windows get Archelon's bar is detected (archelon-titlebars). For an app it gets
-- wrong, add a Lua pattern on its class from user/local.lua (it then never gets a bar):
--   table.insert(require("user.classic").OWN_TITLEBARS, "^my%.app$")
M.OWN_TITLEBARS = { "^org%.archelon%.Files$" }   -- Files draws its own header
-- Never floated by a workspace, nor given its opening size: the shell and apps that float
-- by their own rule (user/rules.lua). Hyprland regexes.
M.OWN_FLOAT = { "org\\.quickshell", "archelon.*", "org\\.pulseaudio\\.pavucontrol" }

-- Small helpers ---------------------------------------------------------------------
local function read(path)
  local f = io.open(path)
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function write(path, s)
  local dir = path:match("^(.*)/[^/]*$")
  if dir then os.execute("mkdir -p '" .. dir .. "'") end
  local f = io.open(path, "w")
  if not f then return false end
  f:write(s)
  f:close()
  return true
end

local function is_shell(class)
  return class == "org.quickshell" or class == "archelon.shell" or class:match("^archelon") ~= nil
end

local function class_of(w)
  return (w.class ~= nil and w.class ~= "" and w.class) or w.initial_class or ""
end

-- A window (Hyprland passes them as userdata) or its address, as a selector.
local function sel(w) return "address:" .. (type(w) == "string" and w or w.address) end

local function on_regular_workspace(w)
  return w.mapped ~= false and w.workspace ~= nil and not w.workspace.special
end

-- Tags set by a rule are listed with a "*" after them.
function M.has_tag(w, tag)
  local tags = w.tags
  if type(tags) == "string" then
    for t in tags:gmatch("[^,%s]+") do
      if t == tag or t == tag .. "*" then return true end
    end
    return false
  end
  for _, t in ipairs(tags or {}) do
    if t == tag or t == tag .. "*" then return true end
  end
  return false
end

local function tag(w, name, on)
  hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. name, window = sel(w) }))
end

local function float(w, on)
  hl.dispatch(hl.dsp.window.float({ action = on and "set" or "unset", window = sel(w) }))
end

function M.draws_own_titlebar(w)
  local class = class_of(w)
  for _, p in ipairs(M.OWN_TITLEBARS) do
    if class:match(p) then return true end
  end
  return false
end

-- Modes -----------------------------------------------------------------------------
function M.is_classic()   -- every workspace floats unless set apart
  return (read(M.STATE) or ""):match("classic") ~= nil
end

function M.modes()
  local t = {}
  for id, mode in (read(M.MODES) or ""):gmatch("(%d+)%s+(%a+)") do t[tonumber(id)] = mode end
  return t
end

local function save_modes(t)
  local ids = {}
  for id in pairs(t) do ids[#ids + 1] = id end
  table.sort(ids)
  local out = {}
  for _, id in ipairs(ids) do out[#out + 1] = id .. " " .. t[id] end
  write(M.MODES, table.concat(out, "\n") .. (#out > 0 and "\n" or ""))
end

-- The desktop and other named workspaces (negative ids) and special ones never float.
function M.floats(id)
  id = tonumber(id)
  if not id or id < 1 then return false end
  local mode = M.modes()[id]
  if mode then return mode == "floating" end
  return M.is_classic()
end

function M.anything_floats()
  if M.is_classic() then return true end
  for _, mode in pairs(M.modes()) do
    if mode == "floating" then return true end
  end
  return false
end

-- The workspace in front, for the shell (the Dock stays up beside floating windows).
local function publish()
  local ws = hl.get_active_workspace and hl.get_active_workspace()
  write(M.CURRENT, ((ws and M.floats(ws.id)) and "classic" or "keyboard") .. "\n")
end
M.publish = publish

-- Where windows open -------------------------------------------------------------------
local step = 0   -- how many steps down the cascade the next window opens
local open_rules = 0

-- The floating workspaces as id ranges a window rule can match.
local LAST = 2147483647
function M.ranges()
  local modes, ranges = M.modes(), {}
  if M.is_classic() then
    local tiled = {}
    for id, mode in pairs(modes) do
      if mode ~= "floating" then tiled[#tiled + 1] = id end
    end
    table.sort(tiled)
    local from = 1
    for _, id in ipairs(tiled) do
      if id > from then ranges[#ranges + 1] = { from, id - 1 } end
      from = id + 1
    end
    ranges[#ranges + 1] = { from, LAST }
  else
    for id, mode in pairs(modes) do
      if mode == "floating" then ranges[#ranges + 1] = { id, id } end
    end
    table.sort(ranges, function(a, b) return a[1] < b[1] end)
  end
  return ranges
end

-- One rule per range: float as it opens, at the opening size, centred, a cascade step
-- down. A rule's position is worked out before the app has settled on a size, so it
-- comes from the size the rule gives.
local function sync_open_rules()
  local d = step * M.STEP
  local move = string.format("(monitor_w-%s)/2+%d (monitor_h-%s)/2+%d", M.OPEN_W, d, M.OPEN_H, d)
  local ranges = M.ranges()
  for i, r in ipairs(ranges) do
    pcall(hl.window_rule, {
      name = "classic-open-" .. i,
      enabled = true,
      match = {
        workspace = string.format("r[%d-%d]", r[1], r[2]),
        modal = false,
        class = "negative:(?:" .. table.concat(M.OWN_FLOAT, "|") .. ")",
      },
      float = true,
      size = M.OPEN_W .. " " .. M.OPEN_H,
      move = move,
      tag = "+" .. M.TAG_OPENED,
    })
  end
  for i = #ranges + 1, open_rules do
    pcall(hl.window_rule, { name = "classic-open-" .. i, enabled = false })
  end
  open_rules = math.max(open_rules, #ranges)
end
M.sync_open_rules = sync_open_rules

-- The monitor's free area: the screen less what the bar and the Dock reserve.
local function free_area(m)
  local s = (m.scale and m.scale > 0) and m.scale or 1
  local mw, mh = m.width / s, m.height / s
  if (m.transform or 0) % 2 == 1 then mw, mh = mh, mw end
  local r = type(m.reserved) == "table" and m.reserved or {}
  return { x = m.x + (r.left or 0), y = m.y + (r.top or 0),
           w = mw - (r.left or 0) - (r.right or 0), h = mh - (r.top or 0) - (r.bottom or 0) }
end

local function bars_on()
  return hl.plugin and hl.plugin.hyprbars ~= nil
end

-- A tiled window coming away: where it was, unless it had the screen or isn't in view.
function M.place(w, spot)
  local m = w.monitor
  if not (m and m.width) then return end
  local a = free_area(m)
  local in_view = spot.x >= a.x and spot.y >= a.y and spot.x + spot.w <= a.x + a.w and spot.y + spot.h <= a.y + a.h
  local whole = spot.w > a.w * M.WHOLE and spot.h > a.h * M.WHOLE
  if in_view and not whole then
    local bar = bars_on() and not M.draws_own_titlebar(w) and M.TITLEBAR or 0
    hl.dispatch(hl.dsp.window.resize({ x = math.floor(spot.w - 2 * M.INSET), y = math.floor(spot.h - 2 * M.INSET - bar), window = sel(w) }))
    hl.dispatch(hl.dsp.window.move({ x = math.floor(spot.x + M.INSET), y = math.floor(spot.y + M.INSET + bar), window = sel(w) }))
    return
  end
  local width = math.min(1100, math.floor(a.w * 0.64))
  local height = math.min(760, math.floor(a.h * 0.68))
  local d = step * M.STEP
  hl.dispatch(hl.dsp.window.resize({ x = width, y = height, window = sel(w) }))
  hl.dispatch(hl.dsp.window.move({ x = math.floor(a.x + (a.w - width) / 2 + d), y = math.floor(a.y + (a.h - height) / 2 + d), window = sel(w) }))
  step = (step + 1) % M.STEPS
end

-- Floating and tiling a workspace's windows ---------------------------------------------
-- Each window's floating place, by address, kept while the session lasts.
local function load_geometry()
  local t = {}
  for addr, x, y, w, h in (read(M.GEOMETRY) or ""):gmatch("(%S+) (%-?%d+) (%-?%d+) (%d+) (%d+)") do
    t[addr] = { x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h) }
  end
  return t
end

local function save_geometry(t)
  local alive = {}
  for _, w in ipairs(hl.get_windows() or {}) do alive[w.address] = true end
  local lines = {}
  for addr, g in pairs(t) do
    if alive[addr] then
      lines[#lines + 1] = string.format("%s %d %d %d %d", addr, g.x, g.y, g.w, g.h)
    end
  end
  write(M.GEOMETRY, table.concat(lines, "\n") .. "\n")
end

-- Its remembered place, if that is still on its screen.
local function remembered(w, g)
  local m = w.monitor
  if not (g and m and m.width) then return false end
  local a = free_area(m)
  if g.x < a.x or g.y < a.y or g.x + g.w > a.x + a.w or g.y + g.h > a.y + a.h then return false end
  hl.dispatch(hl.dsp.window.resize({ x = g.w, y = g.h, window = sel(w) }))
  hl.dispatch(hl.dsp.window.move({ x = g.x, y = g.y, window = sel(w) }))
  return true
end

local function floated_by_us()
  local set = {}
  for _, w in ipairs(hl.get_windows() or {}) do
    if M.has_tag(w, M.TAG_FLOATED) then set[w.address] = true end
  end
  return set
end

-- Every tiled window is tagged and its place read before any is floated: floating one
-- re-lays the rest, and floating a member of a group floats the whole group.
local function float_all(windows)
  local going = {}
  for _, w in ipairs(windows) do
    if not w.floating and (w.fullscreen or 0) == 0 and not is_shell(class_of(w)) and w.at and w.size then
      tag(w, M.TAG_FLOATED, true)
      going[#going + 1] = { w = w, spot = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y } }
    end
  end
  local places = #going > 0 and load_geometry() or {}
  for _, g in ipairs(going) do
    float(g.w, true)
    local ok, done = pcall(remembered, g.w, places[g.w.address])
    if not (ok and done) then pcall(M.place, g.w, g.spot) end
  end
end

-- Only what a workspace floated tiles again; a pinned window stays pinned (and floating).
-- Its floating place is noted first, for the next time.
local function tile(w, ours, places)
  if not ours[w.address] or w.pinned then return end
  if places and w.floating and w.at and w.size then
    places[w.address] = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }
  end
  tag(w, M.TAG_FLOATED, false)
  float(w, false)
end

-- Bring windows in line with their workspace's mode. `workspace`: where a window that is
-- still on its way is going.
function M.arrange(windows, workspace)
  local floating, ours, places, tiled = {}, floated_by_us(), load_geometry(), false
  for _, w in ipairs(windows) do
    local id = tonumber((workspace and workspace.id) or (w.workspace and w.workspace.id))
    if id and id >= 1 then
      if M.floats(id) then
        floating[#floating + 1] = w
      elseif ours[w.address] and not w.pinned then
        tile(w, ours, places)
        tiled = true
      end
    end
  end
  if tiled then save_geometry(places) end
  float_all(floating)
end

-- A window the opening rule floated is the workspace's from then on; the next one opens
-- a step further down.
local function opened(w)
  if not M.has_tag(w, M.TAG_OPENED) then return end
  tag(w, M.TAG_FLOATED, true)
  step = (step + 1) % M.STEPS
  sync_open_rules()
end

-- A maximised window has a floating workspace to itself until another one opens there.
local function unmaximize_others(w)
  local id = w.workspace and w.workspace.id
  if not M.floats(id) then return end
  for _, o in ipairs(hl.get_workspace_windows and hl.get_workspace_windows(tostring(id)) or {}) do
    if o.address ~= w.address and (o.fullscreen or 0) == 1 then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = sel(o) }))
    end
  end
end

-- Keeping windows clear of the bar and the Dock ------------------------------------------
-- An app that grows past the free area after opening (Chrome restoring its last size)
-- would put its titlebar under the bar, where it can't be grabbed: shrink it to fit, and
-- move it inside.
function M.fit(w)
  if not (w and w.floating and on_regular_workspace(w)) or (w.fullscreen or 0) ~= 0 then return end
  if is_shell(class_of(w)) or not (w.monitor and w.at and w.size) then return end
  local a = free_area(w.monitor)
  local g = M.FIT_GAP
  local x0, y0, x1, y1 = a.x + g, a.y + g, a.x + a.w - g, a.y + a.h - g
  local x, y, width, height = w.at.x, w.at.y, w.size.x, w.size.y
  if x >= x0 and y >= y0 and x + width <= x1 and y + height <= y1 then return end
  local nw, nh = math.min(width, x1 - x0), math.min(height, y1 - y0)
  local nx = math.max(x0, math.min(x, x1 - nw))
  local ny = math.max(y0, math.min(y, y1 - nh))
  if nw ~= width or nh ~= height then
    hl.dispatch(hl.dsp.window.resize({ x = math.floor(nw + 0.5), y = math.floor(nh + 0.5), window = sel(w) }))
  end
  hl.dispatch(hl.dsp.window.move({ x = math.floor(nx + 0.5), y = math.floor(ny + 0.5), window = sel(w) }))
end

local function later(fn, ms)
  hl.timer(function() pcall(fn) end, { timeout = ms, type = "oneshot" })
end

-- Titlebars (hyprbars) --------------------------------------------------------------
local function header(key)
  local s = read("/usr/include/hyprland/src/version.h") or ""
  return s:match("#define " .. key .. '%s+"([^"]*)"')
end

-- Hyprland also refuses a plugin built against other versions of its libraries, and
-- those update without a new Hyprland commit. archelon-titlebars keeps the versions a
-- build was made with beside it (hyprbars-8.deps); a build for other ones isn't loaded
-- (it would only fail, with a notice each time) but built again. The same reading as
-- libs() in archelon-titlebars: one name=version per line.
function M.libs()
  local out = {}
  for _, p in ipairs({ "aquamarine", "hyprutils", "hyprgraphics", "hyprcursor", "hyprlang" }) do
    for line in (read("/usr/lib/pkgconfig/" .. p .. ".pc") or ""):gmatch("[^\n]+") do
      local v = line:match("^Version:%s*(.-)%s*$")
      if v then
        if v ~= "" then out[#out + 1] = p .. "=" .. v end
        break
      end
    end
  end
  return table.concat(out, "\n")
end

local function fresh(path)
  local stamp = read((path:gsub("%.so$", ".deps")))
  return stamp ~= nil and stamp:gsub("%s+$", "") == M.libs()
end

function M.plugin_path()
  local commit = header("GIT_COMMIT_HASH")
  if not commit or commit == "" then return nil end
  local data = os.getenv("XDG_DATA_HOME") or (HOME .. "/.local/share")
  -- BUILD in archelon-titlebars: bumped when Archelon's addition to hyprbars changes.
  local path = data .. "/archelon/titlebars/" .. commit .. "/hyprbars-8.so"
  return (read(path) ~= nil and fresh(path)) and path or nil, path
end

-- Hyprland's plugin list can come back empty for a moment while the config reloads; a
-- second build loaded then would run beside the first. So also look at what this
-- process (Hyprland: the config runs inside it) has mapped.
local function bars_loaded()
  for _, p in ipairs(hl.get_loaded_plugins and hl.get_loaded_plugins() or {}) do
    if p.name and p.name:lower():find("hyprbars") then return true end
  end
  return (read("/proc/self/maps") or ""):find("/archelon/titlebars/", 1, true) ~= nil
end

-- Which archelon-titlebars build this Hyprland has loaded (hyprbars-<build>.so mapped
-- into it), or nil.
function M.loaded_build()
  local best
  for n in (read("/proc/self/maps") or ""):gmatch("/archelon/titlebars/[^/\n]+/hyprbars%-(%d+)%.so") do
    best = math.max(best or 0, tonumber(n))
  end
  return best
end

-- The theme's colours (what archelon-theme writes), for the bar.
local function palette()
  local c = { bar = "1d2024", text = "e1e2e8", quiet = "c1c7ce", accent = "94cdf7", danger = "ffb4ab" }
  local j = read(HOME .. "/.cache/dms/dms-colors.json")
  if j then
    local mode = j:match('"mode"%s*:%s*"(%a+)"') or "dark"
    local block = j:match('"colors"%s*:%s*{.-"' .. mode .. '"%s*:%s*(%b{})') or ""
    c.bar = block:match('"surface_container_low"%s*:%s*"#(%x+)"') or c.bar
    c.text = block:match('"on_surface"%s*:%s*"#(%x+)"') or c.text
    c.quiet = block:match('"on_surface_variant"%s*:%s*"#(%x+)"') or c.quiet
    c.accent = block:match('"primary"%s*:%s*"#(%x+)"') or c.accent
    c.danger = block:match('"error"%s*:%s*"#(%x+)"') or c.danger
  end
  return c
end

-- The bar: one quiet strip in the window's own colour, the title centred, and the
-- buttons as thin icons (close, maximise, minimise from the right). Pointing at
-- one lays a soft round highlight under it; close turns red (archelon-titlebars).
-- Glyphs: the window icons in the Nerd Font (Codicons), which every install has.
M.ICONS = { close = "\u{eab8}", maximize = "\u{eab9}", tile = "\u{eb56}", minimize = "\u{eaba}" }

local buttons_added = false
local function style_bars()
  local c = palette()
  local maximize = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]
  hl.config({
    plugin = {
      hyprbars = {
        enabled = true,   -- tiled windows have none (the rule in own_titlebar_rule)
        bar_height = M.TITLEBAR,
        bar_color = "rgb(" .. c.bar .. ")",
        ["col.text"] = "rgb(" .. c.text .. ")",
        bar_text_font = "Inter",
        bar_text_size = 11,
        bar_text_weight = "semibold",
        bar_text_align = "center",
        bar_title_enabled = true,
        bar_part_of_window = true,
        bar_precedence_over_border = true,
        bar_padding = 8,
        bar_button_padding = 2,
        bar_buttons_alignment = "right",
        icon_on_hover = false,
        on_double_click = maximize,
      },
    },
  })
  -- Window snapping's preview (archelon-titlebars): the accent, see-through. Only for a
  -- build with snapping (it adds hyprbars.snap); an older one doesn't know the key.
  if hl.plugin.hyprbars and hl.plugin.hyprbars.snap then
    pcall(hl.config, { plugin = { hyprbars = { snap_color = "rgba(" .. c.accent .. "33)" } } })
  end
  -- The buttons' hover (a build from archelon-titlebars 8 on). An update can reach a
  -- session still running an older build, which can't be unloaded and doesn't know these
  -- keys: Hyprland reports each as an error (pcall doesn't catch that), so they wait for
  -- the next login, when the new build loads.
  if (M.loaded_build() or 0) >= 8 then
    pcall(hl.config, { plugin = { hyprbars = {
      button_hover_color = "rgba(" .. c.text .. "24)",
      close_hover_color = "rgb(e5484d)",
    } } })
  end
  if not buttons_added and hl.plugin.hyprbars and hl.plugin.hyprbars.add_button then
    buttons_added = true
    local function button(icon, action)
      hl.plugin.hyprbars.add_button({ bg_color = "rgba(00000000)", fg_color = "rgb(" .. c.quiet .. ")",
        size = 26, icon = icon, action = action })
    end
    -- Right to left: close, maximise, minimise, the three every desktop has. No tile
    -- button: a tiled window has no bar, so one tiled from its bar lost the bar and the
    -- way back with it. Tiling is Super + T (this window) or Super + L (the workspace).
    button(M.ICONS.close, [[hyprctl dispatch 'hl.dsp.window.close()']])
    button(M.ICONS.maximize, maximize)
    button(M.ICONS.minimize, [[hyprctl eval 'require("user.classic").minimize()']])
  end
end

-- The no-bar rules need the plugin's rule key, so they come after loading.
local own_rules = false
function M.own_titlebar_rule()
  if own_rules or not bars_loaded() then return end
  own_rules = true
  pcall(hl.window_rule, { name = "classic-no-bar-tiled", match = { float = false }, ["hyprbars:no_bar"] = true })
  for i, p in ipairs(M.OWN_TITLEBARS) do
    -- Lua patterns to the regexes Hyprland matches with.
    local re = p:gsub("%%%.", "\\."):gsub("%%%-", "-")
    pcall(hl.window_rule, { name = "classic-own-titlebar-" .. i, match = { class = re }, ["hyprbars:no_bar"] = true })
  end
  pcall(hl.window_rule, { name = "classic-no-bar-shell", match = { class = "^(org\\.quickshell|archelon.*)$" }, ["hyprbars:no_bar"] = true })
  -- Except Settings: a window like any app's (it asks Hyprland for its decorations), with
  -- nothing of its own to move, maximise or close it by. A later rule wins.
  pcall(hl.window_rule, { name = "classic-bar-settings", match = { class = "^archelon\\.shell$", title = "^Settings$", float = true },
    ["hyprbars:no_bar"] = false })
end

-- The load runs apart from Hyprland, so a config reload, a mode change and a finished
-- build (archelon-titlebars) can each ask before the first load has landed, and every
-- one of them would load another copy (two copies crash Hyprland). So the loads take
-- turns on a lock for this Hyprland, and each looks again, under the lock, at what is
-- loaded already. Only a load that took asks for titlebars() again: one that fails (a
-- build cut short) would otherwise come straight back here, and try again for ever.
function M.load_cmd(path)
  local lock = '"$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/archelon-titlebars.lock"'
  local once = [[hyprctl plugin list | grep -qi hyprbars || hyprctl plugin load "$0"; ]]
    .. [[hyprctl plugin list | grep -qi hyprbars]]
  hl.exec_cmd("flock " .. lock .. " sh -c '" .. once .. "' '" .. path .. "'"
    .. " && hyprctl eval 'require(\"user.classic\").titlebars()'")
end

-- Load the bars if they are built for this Hyprland; if not, and something floats, have
-- them built (in the background; archelon-titlebars calls this again when ready).
function M.titlebars()
  if not bars_loaded() then
    local path = M.plugin_path()
    local tag_ = (header("GIT_TAG") or ""):gsub("^v", "")
    local running = hl.version and tostring(hl.version()) or ""
    -- A Hyprland updated but not yet restarted can't load a plugin built for the new one.
    if path and (tag_ == "" or running == "" or running:find(tag_, 1, true)) then
      -- hl.plugin.load from the config doesn't take (0.57.2); hyprctl's loader does, and
      -- once it has, this runs again to colour the bars and add the buttons.
      M.load_cmd(path)
    elseif not path and M.anything_floats() then
      hl.exec_cmd("archelon-titlebars ensure")
    end
  end
  if bars_loaded() then
    pcall(style_bars)
    pcall(M.own_titlebar_rule)
  end
end

-- Apps that draw their own titlebars: minimise and maximise next to close (GTK and
-- Chrome read this) wherever windows float.
local function button_layout()
  local layout = M.anything_floats() and "appmenu:minimize,maximize,close" or "appmenu:close"
  hl.exec_cmd("gsettings set org.gnome.desktop.wm.preferences button-layout '" .. layout .. "'")
end

-- Minimise, restore, tile ------------------------------------------------------------------
function M.minimize(w)
  w = w or hl.get_active_window()
  if not w or is_shell(class_of(w)) then return end
  hl.dispatch(hl.dsp.window.move({ workspace = M.MINIMIZED, window = sel(w), follow = false }))
end

-- Back onto the workspace in front (never the desktop, which stays clear), focused.
function M.restore(address)
  local w = hl.get_window("address:" .. address)
  if not w then return end
  local ws = require("user.workspaces")
  local cur = hl.get_active_workspace()
  local target = (cur and not cur.special and not ws.is_desktop(cur)) and cur.id or ws.nth(1)
  hl.dispatch(hl.dsp.window.move({ workspace = target, window = sel(w), follow = true }))
  hl.dispatch(hl.dsp.focus({ window = sel(w) }))
  hl.dispatch(hl.dsp.window.bring_to_top())
end

-- This window tiles, even on a floating workspace. (The titlebar's tile button did this;
-- a bar from before it went, still in a running session, can call it.)
function M.tile_window(w)
  w = w or hl.get_active_window()
  if not w or not w.floating then return end
  tag(w, M.TAG_FLOATED, false)
  float(w, false)
end

-- Snapping ---------------------------------------------------------------------------
-- Drag a floating window to a screen edge: a half, a corner: a quarter, the top: maximised
-- (the titlebar build, archelon-titlebars). From the keys, Super + Alt + arrows: Left/Right
-- a half; Up maximises, or takes the top quarter of the half it is in; Down gives it back
-- its own size, or takes the bottom quarter. A tiled window swaps, as before.
local snapped = {}
function M.arrow(dir)
  local w = hl.get_active_window()
  local bars = hl.plugin and hl.plugin.hyprbars
  local snap = bars and bars.snap
  if not (w and w.floating and snap) then
    hl.dispatch(hl.dsp.window.swap({ direction = dir }))
    return
  end
  local last = snapped[w.address]
  local left = last == "left" or last == "top_left" or last == "bottom_left"
  local right = last == "right" or last == "top_right" or last == "bottom_right"
  local zone
  if dir == "left" or dir == "right" then
    zone = dir
  elseif dir == "up" then
    zone = left and "top_left" or right and "top_right" or "maximize"
  else
    zone = (last == "left" or last == "top_left") and "bottom_left"
      or (last == "right" or last == "top_right") and "bottom_right" or "restore"
  end
  pcall(snap, zone)
  snapped[w.address] = zone ~= "restore" and zone or nil
end

-- Snap Assist: the shell offers the other windows for the space a snap left empty
-- (archelon-titlebars tells it where); picking one comes here. A minimised window
-- comes back from the Dock first.
function M.assist(address, zone)
  local bars = hl.plugin and hl.plugin.hyprbars
  if not (bars and bars.snap) then return end
  address = tostring(address or ""):lower():gsub("^0x", "")
  if not address:match("^%x+$") then return end
  local w = hl.get_window("address:0x" .. address)
  if not w then return end
  if w.workspace and w.workspace.name == M.MINIMIZED then
    M.restore(w.address)
  else
    hl.dispatch(hl.dsp.focus({ window = sel(w) }))
    hl.dispatch(hl.dsp.window.bring_to_top())
  end
  if not w.floating then float(w, true) end
  pcall(bars.snap, zone, "0x" .. address)
  snapped[w.address] = zone
end

-- Switching ---------------------------------------------------------------------------
-- Apps' own maximise requests reach Hyprland from every window, floating or tiled: a
-- double-click on an app's own titlebar (Chrome, Electron, GTK) maximises it, and the
-- next one gives it back its size, like Archelon's own bar. Hyprland tells every app it
-- is maximised already (so none draws shadows), so apps ask to unmaximise as often as to
-- maximise; Hyprland takes either as "toggle". Ignoring them left the app redrawn as
-- restored, drawn in from its edges, at the same size. A rule can't ignore them for tiled
-- windows only: suppress_event is read once, when a window opens, and stays with it.
-- (user/rules.lua's rule ignores them everywhere; this turns it off.)
M.suppress_maximize = (package.loaded["user.rules"] or {}).suppress_maximize
local function maximize_rules()
  local sup = M.suppress_maximize
  if sup then pcall(sup.set_enabled, sup, false) end
  -- What earlier versions added, still in a session that reloads into this one.
  pcall(hl.window_rule, { name = "classic-tiled-no-maximize", match = { float = false },
    suppress_event = "maximize", enabled = false })
end

-- After any change of mode: rules, windows, bars, the shell.
local function refresh(windows)
  sync_open_rules()
  M.arrange(windows)
  publish()
  M.titlebars()
  button_layout()
end

-- Super + Shift + K: every workspace (those set apart with Super + L join in).
function M.set(mode)
  local on = mode == "classic"
  write(M.STATE, (on and "classic" or "keyboard") .. "\n")
  save_modes({})
  if not on then
    -- Windows waiting in the Dock come back when nothing floats.
    for _, w in ipairs(hl.get_windows() or {}) do
      if w.workspace and w.workspace.name == M.MINIMIZED then M.restore(w.address) end
    end
  end
  -- No notification: the windows themselves, and the bar's desktop mode, show the change.
  refresh(hl.get_windows() or {})
end

function M.toggle() M.set(M.is_classic() and "keyboard" or "classic") end

-- Super + L: the workspace in front only.
function M.toggle_workspace()
  local ws = hl.get_active_workspace()
  local id = ws and tonumber(ws.id)
  if not id or id < 1 or ws.special then return end
  local modes = M.modes()
  local floating = not M.floats(id)
  -- Back to what every workspace does: no longer set apart.
  if floating == M.is_classic() then modes[id] = nil else modes[id] = floating and "floating" or "tiling" end
  save_modes(modes)
  refresh(hl.get_workspace_windows and hl.get_workspace_windows(tostring(id)) or {})
end

-- At every (re)load ------------------------------------------------------------------
if hl.on then
  hl.on("window.open", function(w)
    if not w then return end
    pcall(opened, w)
    pcall(unmaximize_others, w)
    pcall(M.arrange, { w })
    if w.floating then
      local a = w.address
      later(function() M.fit(hl.get_window("address:" .. a)) end, 250)
    end
  end)
  -- A move is still landing when this fires; changing the window under it loses the move.
  hl.on("window.move_to_workspace", function(w, workspace)
    if not w then return end
    later(function() M.arrange({ hl.get_window("address:" .. w.address) or w }, workspace) end, 1)
  end)
  -- A fullscreen window is left alone; once it comes back out it joins its workspace.
  hl.on("window.fullscreen", function(w)
    if not w then return end
    later(function() M.arrange({ hl.get_window("address:" .. w.address) or w }) end, 1)
  end)
  -- An app's own minimise button sends a floating window to the Dock.
  hl.on("window.minimize", function(w, state)
    if state == false or state == 0 then return end
    if w and w.floating then pcall(M.minimize, w) end
  end)
  hl.on("workspace.active", function() pcall(publish) end)
  -- A workspace set apart ends with it: its number may come back as a new one.
  hl.on("workspace.removed", function(ws)
    local id = tonumber(ws) or (ws ~= nil and tonumber(ws.id)) or nil
    local modes = M.modes()
    if id and modes[id] then
      modes[id] = nil
      save_modes(modes)
      pcall(sync_open_rules)
    end
  end)
end

pcall(maximize_rules)
pcall(sync_open_rules)
pcall(function() M.arrange(hl.get_windows() or {}) end)
pcall(publish)
pcall(M.titlebars)

return M
