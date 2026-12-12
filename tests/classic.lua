-- Floating workspaces in config/hypr/user/classic.lua (Super + L, Super + Shift + K), run
-- against a stand-in for Hyprland's hl API: which workspaces float, the opening rules,
-- tiled windows coming away in place, tiling back only what was floated, windows carried
-- between workspaces, minimise and the Dock, snapping.
-- Run: lua tests/classic.lua (from the repo root)
package.path = "config/hypr/?.lua;" .. package.path

local tmp = os.tmpname(); os.remove(tmp); os.execute("mkdir -p " .. tmp)
local env = { HOME = tmp, XDG_STATE_HOME = tmp .. "/state", XDG_RUNTIME_DIR = tmp, XDG_DATA_HOME = tmp .. "/data" }
local real_getenv = os.getenv
os.getenv = function(k) if env[k] ~= nil then return env[k] end return real_getenv(k) end

local dispatched, handlers, rules, execs, windows, timers = {}, {}, {}, {}, {}, {}
local active_ws = { id = 1, name = "1" }
local MON = { x = 0, y = 0, width = 1920, height = 1080, scale = 1, reserved = { top = 40, bottom = 0, left = 0, right = 0 } }
local function dsp(name) return function(arg) return { name = name, arg = arg or {} } end end
local function rule(spec)
  local r = rules[spec.name] or {}
  for k, v in pairs(spec) do r[k] = v end
  r.on = spec.enabled ~= false
  function r.set_enabled(self, v) self.on = v end
  rules[spec.name] = r
  return r
end
local function find(sel)
  local a = sel and sel:match("^address:(.*)$")
  for _, w in ipairs(windows) do if w.address == a then return w end end
end
local function has(w, t) for _, x in ipairs(w.tags) do if x == t then return true end end return false end
hl = {
  dispatch = function(d)
    dispatched[#dispatched + 1] = d
    local w = d.arg.window and find(d.arg.window)
    if not w then return end
    if d.name == "float" then w.floating = d.arg.action == "set" end
    if d.name == "tag" then
      local sign, t = d.arg.tag:sub(1, 1), d.arg.tag:sub(2)
      local kept = {}
      for _, x in ipairs(w.tags) do if x ~= t then kept[#kept + 1] = x end end
      if sign == "+" then kept[#kept + 1] = t end
      w.tags = kept
    end
    if d.name == "move" and d.arg.workspace then
      local ws = d.arg.workspace
      w.workspace = type(ws) == "string" and ws:match("^special:") and { name = ws, special = true, id = -99 } or { id = ws, name = tostring(ws) }
    end
    if d.name == "move" and d.arg.x then w.at = { x = d.arg.x, y = d.arg.y } end
    if d.name == "resize" and d.arg.x then w.size = { x = d.arg.x, y = d.arg.y } end
    if d.name == "fullscreen" and d.arg.action == "unset" then w.fullscreen = 0 end
  end,
  on = function(event, fn)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], fn)
  end,
  timer = function(fn) timers[#timers + 1] = fn; return { set_enabled = function() end } end,
  window_rule = rule,
  exec_cmd = function(c) execs[#execs + 1] = c end,
  get_windows = function() return windows end,
  get_window = find,
  get_workspace_windows = function(id)
    local out = {}
    for _, w in ipairs(windows) do if w.workspace and tostring(w.workspace.id) == tostring(id) then out[#out + 1] = w end end
    return out
  end,
  get_active_window = function() for _, w in ipairs(windows) do if w.active then return w end end end,
  get_active_workspace = function() return active_ws end,
  get_active_monitor = function() return { name = "eDP-1" } end,
  get_workspaces = function() return { { id = 1, name = "1" }, { id = 2, name = "2" }, { id = 3, name = "3" } } end,
  get_loaded_plugins = function() return {} end,
  version = function() return "0.57.2" end,
  plugin = { load = function() end },
  dsp = { focus = dsp("focus"), window = { move = dsp("move"), resize = dsp("resize"), float = dsp("float"), tag = dsp("tag"),
          bring_to_top = dsp("top"), swap = dsp("swap"), fullscreen = dsp("fullscreen") } },
}

-- Hyprland's windows and workspaces are userdata, not tables: say so to the code under test.
local real_type = type
type = function(v)
  if real_type(v) == "table" and (rawget(v, "address") ~= nil or rawget(v, "special") ~= nil) then return "userdata" end
  return real_type(v)
end

local fails, count = 0, 0
local function expect(label, got, want)
  count = count + 1
  if got == want then print("  ok    " .. label)
  else fails = fails + 1; print("  FAIL  " .. label .. "\n        got:  " .. tostring(got) .. "\n        want: " .. tostring(want)) end
end
local function win(address, class, extra)
  local w = { address = address, class = class, initial_class = class, floating = false, mapped = true, tags = {},
              workspace = { id = 1, name = "1" }, monitor = MON, at = { x = 8, y = 48 }, size = { x = 940, y = 1024 } }
  for k, v in pairs(extra or {}) do w[k] = v end
  return w
end
local function fire(event, ...) for _, fn in ipairs(handlers[event] or {}) do fn(...) end end
local function run_timers() local due = timers; timers = {}; for _, fn in ipairs(due) do fn() end end
local function read(p) local f = io.open(p); if not f then return nil end; local s = f:read("a"); f:close(); return (s:gsub("%s+$", "")) end
local function load_fresh()
  handlers = {}
  package.loaded["user.classic"] = nil
  package.loaded["user.workspaces"] = nil
  package.loaded["user.rules"] = { suppress_maximize = rule({ name = "suppress-maximize-events" }) }
  return require("user.classic")
end
local function pos(w) return w.at.x .. "," .. w.at.y .. " " .. w.size.x .. "x" .. w.size.y end

print("== a fresh install: everything tiles")
local C = load_fresh()
expect("not Classic", C.is_classic(), false)
expect("no opening rule", rules["classic-open-1"], nil)
expect("the shell hears: keyboard", read(C.CURRENT), "keyboard")
expect("maximise requests: the global rule is off", rules["suppress-maximize-events"].on, false)
expect("maximise requests: answered for tiled windows too", rules["classic-tiled-no-maximize"] == nil or not rules["classic-tiled-no-maximize"].on, true)
local built = false
for _, c in ipairs(execs) do if c == "archelon-titlebars ensure" then built = true end end
expect("nothing floats: no titlebar build", built, false)

print("== a build for other Hyprland libraries: built again, not loaded")
do
  local _, want = C.plugin_path()
  if want then -- needs Hyprland's headers
    os.execute("mkdir -p '" .. want:match("^(.*)/") .. "'")
    local function put(p, s) local f = io.open(p, "w"); f:write(s); f:close() end
    local stamp = want:gsub("%.so$", ".deps")
    put(want, "so")
    expect("no record of its libraries (an older build): not ready", C.plugin_path(), nil)
    put(stamp, "aquamarine=0.0.1\nhyprgraphics=0.7.0\n")
    expect("other library versions: not ready", C.plugin_path(), nil)
    put(stamp, C.libs() .. "\n")
    expect("these library versions: ready", C.plugin_path(), want)
    os.remove(want); os.remove(stamp)
  end
end

print("== titlebars asked for three times at once: loaded once")
do
  -- The real command, run by sh, against a hyprctl stand-in whose load is slow.
  local n = #execs
  C.load_cmd(tmp .. "/hyprbars-7.so")
  local cmd = execs[n + 1]
  execs[n + 1] = nil
  local bin, sig = tmp .. "/bin", "test-sig"
  os.execute("mkdir -p " .. bin .. " " .. tmp .. "/hypr/" .. sig)
  local f = io.open(bin .. "/hyprctl", "w")
  f:write('#!/bin/sh\nS="' .. tmp .. '/loaded"\n'
    .. 'case "$1 $2" in\n'
    .. '  "plugin list") if [ -s "$S" ]; then echo "Plugin hyprbars by Vaxry"; else echo "no plugins loaded"; fi ;;\n'
    .. '  "plugin load") sleep 0.3; echo "$3" >>"$S" ;;\n'
    .. '  "eval "*) echo x >>"' .. tmp .. '/evals" ;;\n'
    .. 'esac\n')
  f:close()
  os.execute("chmod +x " .. bin .. "/hyprctl")
  local run = "PATH='" .. bin .. ":'\"$PATH\" XDG_RUNTIME_DIR='" .. tmp .. "' HYPRLAND_INSTANCE_SIGNATURE=" .. sig .. " sh -c "
  local q = "'" .. cmd:gsub("'", "'\\''") .. "'"
  os.execute("(" .. run .. q .. " & " .. run .. q .. " & " .. run .. q .. " & wait)")
  local loads = 0
  for _ in (read(tmp .. "/loaded") or ""):gmatch("[^\n]+") do loads = loads + 1 end
  expect("one copy loaded", loads, 1)
  expect("loaded: titlebars() asked again", read(tmp .. "/evals") ~= nil, true)

  -- A build that won't load (cut short): no asking again, which would loop for ever.
  os.remove(tmp .. "/loaded"); os.remove(tmp .. "/evals")
  f = io.open(bin .. "/hyprctl", "w")
  f:write('#!/bin/sh\ncase "$1 $2" in\n'
    .. '  "plugin list") echo "no plugins loaded" ;;\n'
    .. '  "plugin load") echo "could not be loaded: file too short" ;;\n'
    .. '  "eval "*) echo x >>"' .. tmp .. '/evals" ;;\n'
    .. 'esac\n')
  f:close()
  os.execute(run .. q)
  expect("not loaded: titlebars() not asked again", read(tmp .. "/evals"), nil)
end

print("== Super + L: this workspace floats, in place")
windows = {
  win("a1", "com.mitchellh.ghostty", { active = true }),                                  -- left half
  win("a2", "google-chrome", { at = { x = 964, y = 48 } }),                              -- right half
  win("a3", "org.pulseaudio.pavucontrol", { floating = true, at = { x = 600, y = 300 }, size = { x = 600, y = 400 } }),
  win("a4", "org.quickshell"),
  win("b1", "kitty", { workspace = { id = 2, name = "2" }, at = { x = 8, y = 48 }, size = { x = 1904, y = 1024 } }),
}
C.toggle_workspace()
expect("workspace 1 floats", C.floats(1), true)
expect("  workspace 2 still tiles", C.floats(2), false)
expect("  set apart (Super + Shift + K's choice unchanged)", read(C.MODES) .. " / " .. tostring(C.is_classic()), "1 floating / false")
expect("tiled windows float", windows[1].floating and windows[2].floating, true)
expect("  tagged as floated here", has(windows[1], C.TAG_FLOATED) and has(windows[2], C.TAG_FLOATED), true)
expect("  in place, drawn in (no titlebar build yet)", pos(windows[1]), "18,58 920x1004")
expect("  the other half too", pos(windows[2]), "974,58 920x1004")
expect("what floated on its own is left as it is", has(windows[3], C.TAG_FLOATED), false)
expect("the shell's own windows are left alone", windows[4].floating, false)
expect("the other workspace's window still tiles", windows[5].floating, false)
expect("an opening rule for workspace 1 only", rules["classic-open-1"].match.workspace, "r[1-1]")
expect("  it floats, sizes and tags", tostring(rules["classic-open-1"].float) .. " " .. rules["classic-open-1"].size .. " " .. rules["classic-open-1"].tag,
  "true " .. C.OPEN_W .. " " .. C.OPEN_H .. " +" .. C.TAG_OPENED)
expect("  but not for dialogs or apps that float by their own rule", tostring(rules["classic-open-1"].match.modal) .. " " .. rules["classic-open-1"].match.class:sub(1, 9), "false negative:")
expect("the shell hears: classic", read(C.CURRENT), "classic")
local layout_on = false
for _, c in ipairs(execs) do if c:find("minimize,maximize,close", 1, true) then layout_on = true end end
expect("apps that draw their own titlebars show minimise and maximise", layout_on, true)
built = false
for _, c in ipairs(execs) do if c == "archelon-titlebars ensure" then built = true end end
expect("something floats: the titlebars get built", built, true)
local notified = false
for _, c in ipairs(execs) do if c:find("notify%-send") then notified = true end end
expect("no notification (nor anything in the Island): the windows show the change", notified, false)

print("== a window that had the whole screen: the opening size, in the middle")
active_ws = { id = 2, name = "2" }
C.toggle_workspace()
expect("workspace 2 floats", windows[5].floating, true)
expect("  the opening size (1100 wide, 68% of the free height), centred in the free area", pos(windows[5]), "410,206 1100x707")

print("== new windows: floated by the rule, claimed, the next a step down")
local n1 = win("n1", "foot", { floating = true, tags = { C.TAG_OPENED .. "*" }, at = { x = 410, y = 200 }, size = { x = 1100, y = 760 } })
windows[#windows + 1] = n1
local before = rules["classic-open-1"].move
fire("window.open", n1)
expect("claimed for the workspace", has(n1, C.TAG_FLOATED), true)
expect("the next opens a step further", rules["classic-open-1"].move ~= before and rules["classic-open-1"].move:find("+80", 1, true) ~= nil, true)

print("== a maximised window gives way when another opens beside it")
windows[1].fullscreen = 1
active_ws = { id = 1, name = "1" }
local n2 = win("n2", "foot", { floating = true, tags = { C.TAG_OPENED .. "*" }, at = { x = 400, y = 200 }, size = { x = 800, y = 600 } })
windows[#windows + 1] = n2
fire("window.open", n2)
expect("back to its size", windows[1].fullscreen, 0)

print("== the modes survive a reload; windows stay as they are")
C = load_fresh()
expect("workspace 1 still floats", C.floats(1) and C.floats(2), true)
expect("windows still float", windows[1].floating and windows[5].floating, true)

print("== carried between workspaces")
windows[1].workspace = { id = 3, name = "3" }
fire("window.move_to_workspace", windows[1], { id = 3, name = "3" })
run_timers()
expect("onto a tiled workspace: tiles", windows[1].floating, false)
expect("  and is no longer the floating workspace's", has(windows[1], C.TAG_FLOATED), false)
windows[1].workspace = { id = 2, name = "2" }
fire("window.move_to_workspace", windows[1], { id = 2, name = "2" })
run_timers()
expect("onto a floating one: floats", windows[1].floating, true)

print("== tile_window (the old titlebar tile button)")
C.tile_window(windows[1])
expect("that window tiles, on a floating workspace", windows[1].floating, false)

print("== Super + L again: tiles only what it floated")
active_ws = { id = 1, name = "1" }
windows[2].at, windows[2].size = { x = 300, y = 200 }, { x = 900, y = 600 }   -- moved and sized while floating
C.toggle_workspace()
expect("workspace 1 tiles", C.floats(1), false)
expect("  no longer set apart", read(C.MODES), "2 floating")
expect("what it floated tiles", windows[2].floating, false)
expect("what floated on its own still floats", windows[3].floating, true)
expect("  its floating place is noted", (read(C.GEOMETRY) or ""):find("a2 300 200 900 600", 1, true) ~= nil, true)

print("== floating again: each window gets its own floating place back")
windows[2].at, windows[2].size = { x = 8, y = 48 }, { x = 1904, y = 1024 }   -- the tiled layout's
C.toggle_workspace()
expect("exactly where and as big as it was", pos(windows[2]), "300,200 900x600")
windows[2].at, windows[2].size = { x = 2000, y = 200 }, { x = 900, y = 600 }   -- off its screen now
C.toggle_workspace()
windows[2].at, windows[2].size = { x = 8, y = 48 }, { x = 1904, y = 1024 }
C.toggle_workspace()
expect("a place no longer on its screen: the opening size instead", pos(windows[2]) ~= "2000,200 900x600", true)
C.toggle_workspace()
expect("and back to tiled", C.floats(1), false)

print("== Super + Shift + K: every workspace")
C.toggle()
expect("Classic", C.is_classic(), true)
expect("  nothing set apart any more", read(C.MODES), "")
expect("  every workspace floats", C.floats(1) and C.floats(3) and C.floats(42), true)
expect("  but never the desktop or a special one", C.floats(-1337) or C.floats(nil), false)
expect("one opening rule for all of them", rules["classic-open-1"].match.workspace, "r[1-2147483647]")
active_ws = { id = 3, name = "3" }
C.toggle_workspace()
expect("Super + L on 3: it tiles, the rest float", tostring(C.floats(3)) .. " " .. tostring(C.floats(2)) .. " " .. tostring(C.floats(4)), "false true true")
expect("  the rules skip it", rules["classic-open-1"].match.workspace .. " " .. rules["classic-open-2"].match.workspace, "r[1-2] r[4-2147483647]")
fire("workspace.removed", { id = 3, name = "3" })
expect("an emptied workspace goes: its number follows the desktop again", C.floats(3), true)
expect("  one rule again", tostring(rules["classic-open-2"].on), "false")

print("== minimise and the Dock")
for _, w in ipairs(windows) do w.active = nil end
windows[2].active = true
windows[2].floating = true
C.minimize()
expect("Super + H: the active window goes to the Dock's workspace", windows[2].workspace.name, C.MINIMIZED)
fire("window.minimize", windows[5], true)
expect("an app's own minimise button does the same", windows[5].workspace.name, C.MINIMIZED)
C.minimize(windows[4])
expect("the shell's windows can't be minimised", windows[4].workspace.name, "1")
active_ws = { id = 3, name = "3" }
C.restore("a2")
expect("restored onto the workspace in front", windows[2].workspace.name, "3")
active_ws = { name = "desktop", id = -1337 }
C.restore("b1")
expect("  never onto the desktop: the first workspace", windows[5].workspace.name, "1")

print("== whose titlebar: detected; the list is only for overrides")
expect("only Files listed by default (it draws its own header)", #C.OWN_TITLEBARS == 1 and C.OWN_TITLEBARS[1] == "^org%.archelon%.Files$", true)
table.insert(C.OWN_TITLEBARS, "^my%.app$")
expect("an override matches", C.draws_own_titlebar(win("x", "my.app")), true)
expect("  and nothing else", C.draws_own_titlebar(win("x", "mpv")), false)

print("== Super + Alt + arrows: snap a floating window")
local snaps = {}
hl.plugin.hyprbars = { snap = function(z) snaps[#snaps + 1] = z end }
for _, w in ipairs(windows) do w.active = nil end
local s1 = win("s1", "kitty", { floating = true, active = true })
windows[#windows + 1] = s1
local function arrows(...)
  snaps = {}
  for _, d in ipairs({ ... }) do C.arrow(d) end
  return table.concat(snaps, " ")
end
expect("Left: the left half", arrows("left"), "left")
expect("  then Up: its top quarter", arrows("up"), "top_left")
expect("  then Down: the bottom quarter", arrows("down"), "bottom_left")
expect("  then Down again: its own size back", arrows("down"), "restore")
expect("Up on its own: maximised", arrows("up"), "maximize")
expect("Right, Down: the bottom right quarter", arrows("right", "down"), "right bottom_right")
dispatched = {}
s1.floating = false
expect("a tiled window isn't snapped", arrows("left"), "")
expect("  it swaps, as before", dispatched[#dispatched] and dispatched[#dispatched].name, "swap")
hl.plugin.hyprbars = nil

print("== Super + Shift + K again: Keyboard")
C.toggle()
expect("Keyboard", C.is_classic(), false)
expect("minimised windows come back", windows[5].workspace.name ~= C.MINIMIZED, true)
local floated = 0
for _, w in ipairs(windows) do if has(w, C.TAG_FLOATED) and w.floating then floated = floated + 1 end end
expect("everything floated tiles again", floated, 0)
expect("what floated on its own still floats", windows[3].floating, true)
expect("the opening rule is off", tostring(rules["classic-open-1"].on), "false")
expect("the shell hears: keyboard", read(C.CURRENT), "keyboard")

os.execute("rm -rf " .. tmp)
print(("\n%s"):format(fails == 0 and ("all " .. count .. " passed") or (fails .. " of " .. count .. " failed")))
os.exit(fails == 0 and 0 or 1)
