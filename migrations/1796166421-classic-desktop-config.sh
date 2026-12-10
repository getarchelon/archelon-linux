# shellcheck shell=bash
# The Classic desktop: Super + Shift + K switches between tiling and floating windows with
# titlebars that minimise to the Dock (and Super + H minimises); Super + L floats or tiles
# just the workspace in front. This adds user/classic.lua,
# lets it turn the maximise-request rule in user/rules.lua off, and adds its keys to
# user/binds.lua, unless they are taken there. Super + Alt + arrows (swap) also snap the
# window in Classic, if they are still Archelon's swap there.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
binds=$conf/user/binds.lua
rules=$conf/user/rules.lua
classic=$conf/user/classic.lua
[[ -f $binds && ! -L $binds && -f $rules && ! -L $rules ]] || exit 0
[[ -L $classic ]] && exit 0
# Already done (a second run): leave classic.lua and the binds as they are, no new backup.
[[ -f $classic ]] && grep -q 'user\.classic' "$binds" && exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"${LOG:-/dev/null}" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$binds" "$rules" "$backup/"
[[ -f $classic ]] && cp -a "$classic" "$backup/"

install -m 644 "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$classic"

python3 - "$binds" "$rules" <<'PY'
import re, sys
binds, rules = sys.argv[1:3]

s = open(rules).read()
old = 'hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })'
if "suppress_maximize" not in s and old in s:
    s = s.replace(old, "-- Apps' own maximise requests are ignored (tiling decides sizes); the Classic desktop\n"
                       "-- (user/classic.lua) turns this off, so their maximise buttons work there.\n"
                       "local suppress_maximize = " + old, 1)
    if not re.search(r"^return\b", s, re.M):
        s = s.rstrip("\n") + "\n\nreturn { suppress_maximize = suppress_maximize }\n"
    open(rules, "w").write(s)

s = open(binds).read()
if "user.classic" not in s:
    keys = []
    if not re.search(r'M\("SHIFT \+ K"\)|"SUPER \+ SHIFT \+ K"', s):
        keys.append('bind(M("SHIFT + K"), classic.toggle,                                "Classic desktop: floating windows with titlebars (again: tiling)")')
    if not re.search(r'M\("L"\)|"SUPER \+ L"', s):
        keys.append('bind(M("L"),         classic.toggle_workspace,                      "This workspace: floating windows or tiling")')
    if not re.search(r'M\("H"\)|"SUPER \+ H"', s):
        keys.append('bind(M("H"),         function() classic.minimize() end,             "Minimise window to the Dock")')
    block = ('-- Classic desktop (user/classic.lua): floating windows with titlebars, minimise to the Dock.\n'
             'local classic = require("user.classic")\n' + "".join(k + "\n" for k in keys))
    anchor = re.search(r'^bind\(M\("SHIFT \+ C"\).*\n', s, re.M) or re.search(r'^-- Windows -+\n', s, re.M)
    if anchor:
        s = s[:anchor.end()] + block + s[anchor.end():]
    else:
        s = s.replace("\nif #failed > 0 then", "\n" + block + "\nif #failed > 0 then", 1)
    swap = 'bind(M("ALT + " .. dir),   hl.dsp.window.swap({ direction = dir }), "Swap window " .. dir)'
    if s.count(swap) == 1 and s.index(swap) > s.index('require("user.classic")'):
        s = s.replace(swap, 'bind(M("ALT + " .. dir),   function() classic.arrow(dir) end,     "Swap window " .. dir .. " (Classic desktop: snap)")', 1)
        s = s.replace("-- +Shift = move, +Alt = swap, +Ctrl = resize", "-- +Shift = move, +Alt = swap (Classic: snap, user/classic.lua), +Ctrl = resize", 1)
    open(binds, "w").write(s)
PY
info "Super + Shift + K: the Classic desktop (floating windows, titlebars, minimise to the Dock); old copies in ${backup/#$HOME/\~}"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/binds.lua" "$binds"
    cp -a "$backup/rules.lua" "$rules"
    rm -f "$classic"
    hypr_ok --reload || true
    warn "Hyprland rejected the Classic desktop config; put the old files back"
    exit 1
  fi
fi
