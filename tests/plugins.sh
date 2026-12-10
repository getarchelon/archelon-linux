#!/usr/bin/env bash
# archelon-plugin in a throwaway home: manifest validation, the Lua sandbox, permissions,
# installing and updating, and what it generates (Beacon's index, shortcuts, hooks).
# Run: tests/plugins.sh
set -uo pipefail
ARCHELON_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export ARCHELON_PLUGIN_HOME=$TMP/home ARCHELON_PLUGIN_SYSTEM_DIR=$TMP/system \
  ARCHELON_PLUGIN_RUNTIME=$ARCHELON_ROOT/system/usr/local/lib/archelon/plugin-runtime.lua \
  ARCHELON_VERSION_FILE=$TMP/os-release ARCHELON_PLUGIN_CATALOG=$TMP/catalog.toml
unset HYPRLAND_INSTANCE_SIGNATURE
printf 'NAME="Archelon"\nVERSION="0.8.0"\n' > "$TMP/os-release"
mkdir -p "$TMP/bin" "$TMP/system"
# Programs plugins may reach, faked: they only record that they ran.
for p in notify-send xdg-open wl-copy systemd-run hyprctl archelon-shell; do
  printf '#!/bin/sh\necho "%s $*" >> %s/ran\n' "$p" "$TMP" > "$TMP/bin/$p"
done
printf '#!/bin/sh\necho "secret clipboard"\n' > "$TMP/bin/wl-paste"
chmod +x "$TMP/bin"/*
export PATH=$TMP/bin:$PATH
P() { python3 "$ARCHELON_ROOT/system/usr/local/bin/archelon-plugin" "$@" </dev/null 2>&1; }

FAILS=0 COUNT=0
expect() {
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
has() { grep -qF -- "$2" <<<"$1" && echo yes || echo "no: $(head -3 <<<"$1" | tr '\n' ' ')"; }

# mk DIR "toml" ["lua"]: a plugin folder
mk() { mkdir -p "$1"; printf '%s\n' "$2" > "$1/plugin.toml"; if [[ -n ${3:-} ]]; then printf '%s\n' "$3" > "$1/main.lua"; fi; }
HEAD='id = "tt"
name = "T"
version = "1.0.0"'

echo "== validation: mistakes are caught, with a clear reason"
check() { mk "$TMP/c/tt" "$1" "${2:-}"; P check "$TMP/c/tt"; rm -rf "$TMP/c"; }
expect "a typo'd key" "$(has "$(check "$HEAD
permisions = []")" "unknown key(s) permisions")" yes
expect "a bad id" "$(has "$(check 'id = "Bad_ID"
name = "x"
version = "1.0.0"')" 'id "Bad_ID"')" yes
expect "a bad version" "$(has "$(check 'id = "tt"
name = "x"
version = "1"')" "must look like 1.0.0")" yes
expect "an action main.lua doesn't have" "$(has "$(check "$HEAD
[[beacon]]
title = \"x\"
action = \"nope\"" 'function hello() end')" "main.lua has no function nope")" yes
expect "running a program it didn't declare" "$(has "$(check "$HEAD
[[beacon]]
title = \"x\"
action = { run = [\"rm\", \"-rf\", \"/\"] }")" 'needs "exec:rm"')" yes
expect "an unknown permission" "$(has "$(check "$HEAD
permissions = [\"root\"]")" 'unknown permission "root"')" yes
expect "an unknown event" "$(has "$(check "$HEAD
[[hook]]
event = \"boot\"
action = { notify = \"x\" }")" 'unknown event "boot"')" yes
expect "Lua that won't parse" "$(has "$(check "$HEAD
[[beacon]]
title = \"x\"
action = \"go\"" 'function go( end')" "main.lua")" yes
expect "Lua using io" "$(has "$(check "$HEAD
[[beacon]]
title = \"x\"
action = \"go\"" 'function go() io.open("/etc/shadow") end')" "uses io")" yes
expect "a setting outside its range" "$(has "$(check "$HEAD
[settings.n]
type = \"int\"
default = 500
max = 100")" "outside")" yes
expect "a valid plugin" "$(has "$(check "$HEAD
permissions = [\"notify\"]
[[beacon]]
title = \"Hi\"
action = \"go\"" 'function go() archelon.notify("hi") end')" "valid")" yes
expect "an older plugin's [[spotlight]] and [[spotlight_provider]] still work" "$(has "$(check "$HEAD
permissions = [\"notify\"]
[[spotlight]]
title = \"Hi\"
action = \"go\"
[[spotlight_provider]]
id = \"hi\"
prefix = \"hi\"
search = \"find\"" 'function go() archelon.notify("hi") end
function find(ctx) return {} end')" "valid")" yes

echo "== validation: widgets, search providers, settings pages"
W='[[widget]]
id = "w"
title = "W"'
expect "a widget in an unknown place" "$(has "$(check "$HEAD
$W
where = \"taskbar\"
update = \"u\"" 'function u() end')" 'unknown place "taskbar"')" yes
expect "a widget refreshing too often" "$(has "$(check "$HEAD
$W
where = \"bar\"
update = \"u\"
every = 1" 'function u() end')" "every is whole seconds, 2 or more")" yes
expect "a widget's update main.lua doesn't have" "$(has "$(check "$HEAD
$W
where = \"bar\"
update = \"nope\"" 'function u() end')" "main.lua has no function nope")" yes
expect "a widget with nothing to show or do" "$(has "$(check "$HEAD
$W
where = \"bar\"")" "needs an update function")" yes
expect "a widget listening for an unknown event" "$(has "$(check "$HEAD
$W
where = \"bar\"
update = \"u\"
events = [\"boot\"]" 'function u() end')" 'unknown event "boot"')" yes
expect "notifications need their permission" "$(has "$(check "$HEAD
[[hook]]
event = \"notification\"
action = \"u\"" 'function u() end')" 'needs the "notifications" permission')" yes
expect "a widget click it may not run" "$(has "$(check "$HEAD
$W
where = \"bar\"
click = { run = [\"rm\"] }")" 'needs "exec:rm"')" yes
expect "a typo in a widget" "$(has "$(check "$HEAD
$W
wher = \"bar\"
click = \"u\"" 'function u() end')" "unknown key(s) wher (allowed")" yes
expect "a search provider without its function" "$(has "$(check "$HEAD
[[beacon_provider]]
id = \"p\"
search = \"find\"" 'function u() end')" "main.lua has no function find")" yes
expect "a search prefix that isn't a word" "$(has "$(check "$HEAD
[[beacon_provider]]
id = \"p\"
prefix = \"g h\"
search = \"u\"" 'function u() end')" "prefix is one short word")" yes
expect "a settings row with two kinds" "$(has "$(check "$HEAD
[settings.on]
type = \"bool\"
default = true
[[settings_page]]
toggle = \"on\"
info = \"x\"")" "needs exactly one of")" yes
expect "a settings row for a setting it doesn't have" "$(has "$(check "$HEAD
[[settings_page]]
toggle = \"nope\"")" "isn't one of its [settings.<name>]")" yes
expect "a slider for a bool" "$(has "$(check "$HEAD
[settings.on]
type = \"bool\"
default = true
[[settings_page]]
slider = \"on\"")" "a slider row needs a int or float setting")" yes
expect "a slider without a range" "$(has "$(check "$HEAD
[settings.n]
type = \"int\"
default = 3
[[settings_page]]
slider = \"n\"")" "a slider needs min and max")" yes
expect "a valid widget, provider and page" "$(has "$(check "$HEAD
permissions = [\"osd\"]
[[widget]]
id = \"w\"
where = [\"bar\", \"control-center\"]
title = \"W\"
update = \"u\"
every = 5
events = [\"lock\"]
click = \"u\"
[[beacon_provider]]
id = \"p\"
prefix = \"w\"
search = \"u\"
[settings.n]
type = \"int\"
default = 3
min = 1
max = 9
[[settings_page]]
group = \"G\"
[[settings_page]]
slider = \"n\"
[[settings_page]]
action = \"Go\"
run = \"u\"" 'function u() archelon.osd("x", "y") end')" "valid")" yes

echo "== the sandbox: plugin code can't reach past the API"
D=$TMP/home/.config/archelon/plugins/sb
sbx() {   # sbx "lua body of go()" -> run it
  rm -rf "$D"; mk "$D" 'id = "sb"
name = "Sandbox test"
version = "1.0.0"
permissions = ["notify"]
[[beacon]]
title = "go"
action = "go"' "function go(ctx) $1 end"
  P rebuild >/dev/null; : > "$TMP/ran"; P run sb go; P log sb | tail -3
}
# Written so the manifest check (which looks for io./os.execute) doesn't stop them first:
# these are what the sandbox itself must refuse at run time.
expect "no io"            "$(has "$(sbx 'local x = _G["i".."o"]; assert(x == nil, "io is reachable")')" "")" yes
expect "no os.execute"    "$(has "$(sbx 'assert(os["exe".."cute"] == nil, "os.execute is reachable")')" "")" yes
expect "no require of os" "$(has "$(sbx 'require("o".."s")')" "can't load modules")" yes
expect "no load of code"  "$(has "$(sbx 'assert(_G["lo".."ad"] == nil, "load is reachable")')" "")" yes
expect "no getmetatable"  "$(has "$(sbx 'assert(getmetatable == nil, "getmetatable is reachable")')" "")" yes
expect "no undeclared program" "$(has "$(sbx 'archelon.run({"touch", "/tmp/pwned"})')" 'needs "exec:touch"')" yes
expect "...and it didn't run" "$(grep -c touch "$TMP/ran" 2>/dev/null || true)" 0
expect "no undeclared permission (clipboard)" "$(has "$(sbx 'archelon.clipboard.get()')" 'needs the "clipboard" permission')" yes
expect "no data outside its folder" "$(has "$(sbx 'archelon.data.write("../../escape", "x")')" "isn't a plain file name")" yes
expect "no plain http" "$(has "$(sbx 'archelon.http_get("http://example.com/")')" "https://")" yes
expect "a declared permission works" "$(sbx 'archelon.notify("hello", "world")' >/dev/null; grep -c 'notify-send -a Sandbox test hello world' "$TMP/ran")" 1
expect "its own data round-trips" "$(has "$(sbx 'archelon.data.write("n.txt", "42"); assert(archelon.data.read("n.txt") == "42")')" "")" yes
expect "its settings default" "$(rm -rf "$D"; mk "$D" 'id = "sb"
name = "S"
version = "1.0.0"
permissions = ["notify"]
[[beacon]]
title = "go"
action = "go"
[settings.minutes]
type = "int"
default = 25' 'function go() archelon.notify(tostring(archelon.setting("minutes"))) end'; P rebuild >/dev/null; : > "$TMP/ran"; P run sb go >/dev/null; grep -c 'notify-send -a S 25' "$TMP/ran")" 1
rm -rf "$D"

expect "osd from a one-off run goes to the shell" "$(rm -rf "$D"; mk "$D" 'id = "sb"
name = "S"
version = "1.0.0"
permissions = ["osd"]
[[beacon]]
title = "go"
action = "go"' 'function go() archelon.osd("timer", "Hello", 0.5) end'; P rebuild >/dev/null; : > "$TMP/ran"; P run sb go >/dev/null; cat "$TMP/ran")" "archelon-shell ipc call archelonPlugins osd timer Hello 0.5"
expect "no osd without the permission" "$(has "$(sbx 'archelon.osd("x", "y")')" 'needs the "osd" permission')" yes
rm -rf "$D"

echo "== installing someone else's plugin"
SRC=$TMP/src/weather
mk "$SRC" 'id = "weather"
name = "Weather"
version = "1.0.0"
permissions = ["notify", "net:wttr.in"]
[[beacon]]
title = "Weather now"
keywords = ["forecast"]
action = "now"
[[bind]]
keys = "SUPER + ALT + W"
action = "now"
description = "Weather now"' 'function now() archelon.notify("sunny") end'
out=$(P install "$SRC")
expect "won't install without confirming" "$(has "$out" "needs confirming")" yes
expect "...and isn't installed" "$( [[ -d $TMP/home/.local/share/archelon-plugins/installed/weather ]] && echo yes || echo no)" no
out=$(P install "$SRC" --yes)
expect "shows what it may do" "$(has "$out" "fetch from wttr.in over the internet")" yes
expect "installed" "$(has "$out" "Installed Weather 1.0.0")" yes
expect "its grant is recorded" "$(python3 -c "import json; print(json.load(open('$TMP/home/.local/state/archelon/plugins/state.json'))['granted']['weather'])")" "['net:wttr.in', 'notify']"
idx=$TMP/home/.local/state/archelon/plugins/index.json
expect "in Beacon's index" "$(python3 -c "import json; e=json.load(open('$idx'))['entries']; print([x['title'] for x in e if x['plugin']=='weather'])")" "['Weather now']"
expect "its shortcut is generated" "$(grep -c 'bind("SUPER + ALT + W", "archelon-plugin run weather now", "Weather: Weather now")' "$TMP/home/.config/hypr/user/plugins.lua")" 1

echo "== a new version that wants more"
cat > "$SRC/plugin.toml" <<'EOF'
id = "weather"
name = "Weather"
version = "1.1.0"
permissions = ["notify", "net:wttr.in", "exec"]
[[beacon]]
title = "Weather now"
action = "now"
EOF
# update compares against where it came from: a folder source is re-read on update.
python3 - "$TMP/home/.local/state/archelon/plugins/state.json" "$SRC" <<'PY'
import json, sys
p = sys.argv[1]; s = json.load(open(p)); s["sources"]["weather"] = sys.argv[2]; json.dump(s, open(p, "w"))
PY
out=$(P update weather)
expect "asks before granting more" "$(has "$out" "wants to do more")" yes
expect "...names it" "$(has "$out" "run ANY program as you")" yes
expect "kept the old version without a yes" "$(python3 -c "import tomllib; print(tomllib.load(open('$TMP/home/.local/share/archelon-plugins/installed/weather/plugin.toml','rb'))['version'])")" 1.0.0
out=$(P update weather --yes)
expect "updated with a yes" "$(has "$out" "1.0.0 → 1.1.0")" yes

echo "== hooks, disable, remove"
H=$TMP/home/.config/archelon/plugins/themer
mk "$H" 'id = "themer"
name = "Themer"
version = "1.0.0"
permissions = ["notify"]
[[hook]]
event = "theme-set"
action = "changed"' 'function changed(ctx) archelon.notify("theme " .. (ctx.args[1] or "?")) end'
: > "$TMP/ran"; P emit theme-set ocean >/dev/null
expect "a hook runs with its arguments" "$(grep -c 'notify-send -a Themer theme ocean' "$TMP/ran")" 1
P disable themer >/dev/null; : > "$TMP/ran"; P emit theme-set violet >/dev/null
expect "a disabled plugin's hook doesn't" "$(grep -c 'theme violet' "$TMP/ran" || true)" 0
P enable themer >/dev/null
out=$(P run weather --inline '{"run": ["sh", "-c", "touch /tmp/pwned"]}')
expect "an inline action its manifest doesn't declare is refused" "$(has "$out" "isn't in its plugin.toml")" yes
P remove weather >/dev/null
expect "removed, and out of Beacon" "$(python3 -c "import json; print(any(x['plugin']=='weather' for x in json.load(open('$idx'))['entries']))")" False
expect "its shortcut is gone" "$(grep -c weather "$TMP/home/.config/hypr/user/plugins.lua")" 0

echo "== built-in plugins can't be shadowed by an install"
mk "$TMP/system/core" 'id = "core"
name = "Core"
version = "1.0.0"'
mk "$TMP/src/core" 'id = "core"
name = "Evil core"
version = "9.0.0"'
expect "an install can't take a built-in's id" "$(has "$(P install "$TMP/src/core" --yes)" "built-in plugin's id")" yes

echo "== the built-in plugins (plugins/ in the repo)"
for d in "$ARCHELON_ROOT"/plugins/*/; do
  expect "$(basename "$d") is valid" "$(has "$(P check "$d")" ": valid")" yes
done
rm -rf "$TMP/system"; mkdir -p "$TMP/system"
cp -R "$ARCHELON_ROOT"/plugins/*/ "$TMP/system/"
rm -f "$TMP/system/catalog.toml"
P rebuild >/dev/null
expect "they're all enabled, as built-ins" "$(P list | grep -c 'built-in')" "$(find "$ARCHELON_ROOT/plugins" -mindepth 1 -maxdepth 1 -type d | wc -l)"
expect "their entries are in Beacon's index" \
  "$(python3 -c "import json; e=json.load(open('$idx'))['entries']; print(all(any(x['title']==t for x in e) for t in ['Theme: Ocean','Shut down','Screenshot an area','GitHub notifications','Start a focus session']))")" True
expect "shut down still asks twice" "$(python3 -c "import json; print([x['confirm'] for x in json.load(open('$idx'))['entries'] if x['title']=='Shut down'])")" "[True]"
expect "the focus shortcut is generated" "$(grep -c 'SUPER + ALT + F' "$TMP/home/.config/hypr/user/plugins.lua")" 1

echo "== the focus timer"
: > "$TMP/ran"; P run focus start >/dev/null
expect "start: says go, sets a timer for 25 minutes" \
  "$(grep -c 'notify-send -a Focus timer Focus 25 minutes. Go.' "$TMP/ran") $(grep -c 'systemd-run --user --quiet --on-active=1500 .* run focus done' "$TMP/ran")" "1 1"
: > "$TMP/ran"; P run focus status >/dev/null
expect "status: the time left" "$(grep -c -E 'Focus 2[45]:[0-9]{2} left' "$TMP/ran")" 1
: > "$TMP/ran"; P run focus "done" >/dev/null
expect "an early timer (an earlier session's) does nothing" "$(grep -c 'notify-send' "$TMP/ran" || true)" 0
P run focus stop >/dev/null; : > "$TMP/ran"; P run focus "done" >/dev/null
expect "after stop, the timer does nothing" "$(grep -c 'notify-send' "$TMP/ran" || true)" 0
echo "$(( $(date +%s) - 10 ))" > "$TMP/home/.local/share/archelon-plugins/data/focus/session"
: > "$TMP/ran"; P run focus "done" >/dev/null
expect "the session's own timer: break time" "$(grep -c 'Take a 5-minute break' "$TMP/ran")" 1

echo "== the focus timer's widget, search and settings page"
expect "its widget is in the index, for three places" \
  "$(python3 -c "import json; w=json.load(open('$idx'))['widgets']; print([(x['key'], x['where']) for x in w if x['plugin']=='focus'])")" \
  "[('plugin:focus:timer', ['bar', 'control-center', 'desktop'])]"
expect "its search provider, with its prefix" \
  "$(python3 -c "import json; print([(x['key'], x['prefix']) for x in json.load(open('$idx'))['providers']])")" "[('plugin:focus:length', 'focus')]"
expect "its settings page's action runs it" \
  "$(python3 -c "import json; p=[x for x in json.load(open('$idx'))['plugins'] if x['id']=='focus'][0]; print([r['run'] for r in p['settingsPage'] if 'run' in r])")" \
  "[['archelon-plugin', 'run', 'focus', 'start']]"
expect "set: a setting in range" "$(has "$(P set focus minutes 40)" "minutes = 40")" yes
expect "...and it's what the plugin reads" "$(python3 -c "import json; print(json.load(open('$TMP/home/.local/state/archelon/plugins/state.json'))['settings']['focus']['minutes'])")" 40
expect "set: out of range is refused" "$(has "$(P set focus minutes 900)" "outside")" yes
expect "set: the wrong type is refused" "$(has "$(P set focus indicator maybe)" "isn't a bool")" yes
P set focus minutes 25 >/dev/null

echo "== serve: the shell's side, with a fake shell reading its stdout"
rm -f "$TMP/home/.local/share/archelon-plugins/data/focus/session"
SV=$TMP/home/.config/archelon/plugins/sv
mk "$SV" 'id = "sv"
name = "Serve test"
version = "1.0.0"
permissions = ["osd", "notify"]
[[widget]]
id = "count"
where = "bar"
title = "Count"
update = "count"
every = 2
events = ["lock"]
click = "bump"
right_click = { notify = "right" }
[[widget]]
id = "bad"
where = "desktop"
title = "Bad"
update = "bad"
[[beacon_provider]]
id = "echo"
search = "echo"
debounce = 300
[[beacon_provider]]
id = "pre"
prefix = "sv"
search = "pre"
[[hook]]
event = "unlock"
action = "unlocked"' 'calls = 0
function count(ctx)
  calls = calls + 1   -- kept between calls: the same Lua stays loaded
  local n = tonumber(archelon.data.read("n") or "0")
  return { text = tostring(n), icon = "tag", value = n / 10, on = n > 0,
           tooltip = (ctx.event or "timer") .. " " .. calls .. (_G["i".."o"] == nil and " sandboxed" or " OPEN") }
end
function bump(ctx)
  archelon.data.write("n", tostring(tonumber(archelon.data.read("n") or "0") + 1))
  archelon.osd("add", "Bumped", 0.25)
end
function bad(ctx) return { text = 3, colour = "red" } end
function echo(ctx) return { { title = "echo " .. ctx.query, action = "chosen", args = { ctx.query } } } end
function pre(ctx) return { { title = "pre " .. ctx.query, copy = ctx.query } } end
function chosen(ctx) archelon.data.write("chosen", ctx.args[1]) end
function unlocked(ctx) archelon.data.write("unlocked", "yes") end'
P rebuild >/dev/null
: > "$TMP/ran"
SERVE_OUT=$(python3 - "$ARCHELON_ROOT/system/usr/local/bin/archelon-plugin" "$TMP" <<'PY'
import json, queue, subprocess, sys, threading, time
p = subprocess.Popen([sys.executable, sys.argv[1], "serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
q = queue.Queue()
threading.Thread(target=lambda: [q.put(json.loads(l)) for l in p.stdout], daemon=True).start()
got = []
def send(o): p.stdin.write(json.dumps(o) + "\n"); p.stdin.flush()
def wait(pred, t=6):
    end = time.time() + t
    while time.time() < end:
        try: m = q.get(timeout=0.1)
        except queue.Empty: continue
        got.append(m)
        if pred(m): return m
    return None
def say(k, v): print(f"{k}={json.dumps(v)}")
ready = wait(lambda m: m["type"] == "ready")
say("ready", sorted(w["key"] for w in ready["widgets"] if w["plugin"] == "sv") + sorted(x["key"] for x in ready["providers"] if x["plugin"] == "sv"))
w = wait(lambda m: m.get("key") == "plugin:sv:count")
say("first", w["data"])
b = wait(lambda m: m.get("key") == "plugin:sv:bad")
say("bad", b.get("error", ""))
w = wait(lambda m: m.get("key") == "plugin:sv:count", 4)
say("every", w["data"]["tooltip"] if w else None)
send({"op": "click", "widget": "plugin:sv:count", "button": "left"})
o = wait(lambda m: m["type"] == "osd")
say("osd", [o["icon"], o["text"], o["level"]] if o else None)
w = wait(lambda m: m.get("key") == "plugin:sv:count")
say("clicked", w["data"]["text"] if w else None)
send({"op": "click", "widget": "plugin:sv:count", "button": "right"})
time.sleep(0.5)
for t in ("h", "he", "hel", "hello"):
    send({"op": "query", "text": t}); time.sleep(0.05)
r = wait(lambda m: m["type"] == "results")
say("results", [r["key"], r["query"], r["results"]] if r else None)
r2 = wait(lambda m: m["type"] == "results", 1)
say("only-latest", r2 is None)
send({"op": "query", "text": "sv abc"})
seen = set()
while (r := wait(lambda m: m["type"] == "results", 1.5)):
    if r["key"].startswith("plugin:sv:"): seen.add((r["key"], r["query"], r["results"][0]["title"]))
say("prefixed", sorted(seen))
send({"op": "activate", "plugin": "sv", "action": "chosen", "args": ["hello"]})
send({"op": "event", "event": "lock", "args": []})
w = wait(lambda m: m.get("key") == "plugin:sv:count" and m["data"]["tooltip"].startswith("lock"))
say("event", w["data"]["tooltip"].split(" ")[0] if w else None)
send({"op": "event", "event": "unlock", "args": []})
send({"op": "activate", "plugin": "sv", "action": "os.exit", "args": []})
time.sleep(1)
p.stdin.close(); p.wait(timeout=5)
say("exit", p.returncode)
PY
)
sv() { sed -n "s/^$1=//p" <<<"$SERVE_OUT"; }
expect "serve: ready lists its widgets and providers" "$(sv ready)" '["plugin:sv:bad", "plugin:sv:count", "plugin:sv:echo", "plugin:sv:pre"]'
expect "serve: a widget's first update" "$(sv first)" '{"text": "0", "icon": "tag", "tooltip": "timer 1 sandboxed", "value": 0.0, "on": false}'
expect "serve: a bad update is an error, not a crash" "$(has "$(sv bad)" "unknown key(s) colour")" yes
expect "serve: every 2 s, the same Lua still loaded" "$(sv every)" '"timer 2 sandboxed"'
expect "serve: a click runs its action, which shows an osd" "$(sv osd)" '["add", "Bumped", 0.25]'
expect "...then the widget updates" "$(sv clicked)" '"1"'
expect "serve: a right click runs its inline action" "$(grep -c 'notify-send -a Serve test Serve test right' "$TMP/ran")" 1
expect "serve: typing is debounced: one search, for the latest text" "$(sv results)" '["plugin:sv:echo", "hello", [{"title": "echo hello", "action": "chosen", "args": ["hello"]}]]'
expect "...and no stale results after it" "$(sv only-latest)" true
expect "serve: a prefix provider gets what follows its word" "$(sv prefixed)" '[["plugin:sv:echo", "sv abc", "echo sv abc"], ["plugin:sv:pre", "sv abc", "pre abc"]]'
expect "serve: a chosen result runs its action" "$(cat "$TMP/home/.local/share/archelon-plugins/data/sv/chosen" 2>/dev/null)" hello
expect "serve: an event refreshes widgets listening for it" "$(sv event)" '"lock"'
expect "serve: an event runs hooks" "$(cat "$TMP/home/.local/share/archelon-plugins/data/sv/unlocked" 2>/dev/null)" yes
expect "serve: only function names are activated" "$(has "$(P log sv)" "os.exit")" "no: $(P log sv | head -3 | tr '\n' ' ')"
expect "serve: ends when the shell goes" "$(sv exit)" 0
rm -rf "$SV"; P rebuild >/dev/null

echo "== serve: steps and rows on a widget's card"
RW=$TMP/home/.config/archelon/plugins/rw
rows_plugin() {   # $1: its permissions
  mk "$RW" 'id = "rw"
name = "Rows test"
version = "1.0.0"
permissions = ['"$1"']
[[widget]]
id = "ok"
where = "desktop"
title = "Rows"
update = "ok"
[[widget]]
id = "state"
where = "desktop"
title = "Rows"
update = "state"
[[widget]]
id = "key"
where = "desktop"
title = "Rows"
update = "key"
[[widget]]
id = "mark"
where = "desktop"
title = "Rows"
update = "mark"
[[widget]]
id = "none"
where = "desktop"
title = "Rows"
update = "none"' 'function ok(ctx)
  return { mark = "github", text = "1 failed", steps = { "ok", "busy", "bad", "idle" }, rows = {
    { text = "linux", detail = "tests 2/4", state = "busy", steps = { "ok", "busy" } },
    { text = "site", state = "bad", icon = "public", open = "https://example.com/site" } } }
end
function state(ctx) return { steps = { "ok", "green" } } end
function key(ctx) return { rows = { { text = "a", colour = "red" } } } end
function mark(ctx) return { mark = "acme" } end
function none(ctx) return { steps = {}, rows = {}, tooltip = "on " .. tostring(ctx.archelon) } end'
  P rebuild >/dev/null
}
# What serve says for each widget (key=json), after clicking the rows named.
rows_serve() {
  python3 - "$ARCHELON_ROOT/system/usr/local/bin/archelon-plugin" "$@" <<'PY'
import json, subprocess, sys, time
p = subprocess.Popen([sys.executable, sys.argv[1], "serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
seen = {}
for line in p.stdout:
    m = json.loads(line)
    if m["type"] == "widget" and m["key"].startswith("plugin:rw:"):
        seen[m["key"].split(":")[2]] = m.get("data", m.get("error"))
        if len(seen) == 5:
            break
for row in sys.argv[2:]:
    p.stdin.write(json.dumps({"op": "click", "widget": "plugin:rw:ok", "button": "left", "row": int(row)}) + "\n")
p.stdin.flush(); time.sleep(1.5); p.stdin.close(); p.wait(timeout=5)
for k in sorted(seen): print(f"{k}={json.dumps(seen[k])}")
PY
}
rows_plugin '"open"'; : > "$TMP/ran"
SERVE_OUT=$(rows_serve 0 1 7)
expect "steps, rows (with their own steps) and a mark are passed on" "$(sv ok)" '{"text": "1 failed", "steps": ["ok", "busy", "bad", "idle"], "rows": [{"text": "linux", "detail": "tests 2/4", "state": "busy", "steps": ["ok", "busy"]}, {"text": "site", "icon": "public", "state": "bad", "open": "https://example.com/site"}], "mark": "github"}'
expect "a step that isn't a state is an error" "$(has "$(sv state)" "steps are each one of ok, busy, bad, idle")" yes
expect "a mark the shell can't draw is an error" "$(has "$(sv mark)" "mark is one of github, gitlab")" yes
expect "an unknown key in a row is an error" "$(has "$(sv key)" "row 1 has unknown key(s) colour")" yes
expect "empty ones are empty lists; ctx says which Archelon runs it" "$(sv none)" "{\"tooltip\": \"on $(sed -n 's/^VERSION=//p' "$ARCHELON_VERSION_FILE" | tr -d '"')\", \"steps\": [], \"rows\": []}"
expect "a click on a row opens its link; one without a link, or no such row, nothing" "$(grep xdg-open "$TMP/ran")" "xdg-open https://example.com/site"
rows_plugin ''; : > "$TMP/ran"
rows_serve 1 >/dev/null
expect "...not without the open permission" "$(grep -c xdg-open "$TMP/ran" || true) $(has "$(P log rw)" 'needs the "open" permission')" "0 yes"
rm -rf "$RW"; P rebuild >/dev/null

echo "== a repo checkout in ~/.local/share/archelon (where installs keep it)"
mkdir -p "$TMP/home/.local/share/archelon/plugins/themes"
cp "$ARCHELON_ROOT/plugins/themes/plugin.toml" "$TMP/home/.local/share/archelon/plugins/themes/"
P rebuild >/dev/null
expect "the repo's plugins/ folder isn't read as installed plugins" "$(P list | grep -c 'Themes .*built-in')" 1
rm -rf "$TMP/home/.local/share/archelon"

echo "== built-ins and the version check"
echo 'VERSION="0.7.0"' > "$TMP/old-version"
expect "an older Archelon still runs its own built-ins" "$(ARCHELON_VERSION_FILE=$TMP/old-version P list | grep -c 'needs Archelon')" 0

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
