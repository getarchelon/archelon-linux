# shellcheck shell=bash
# Windows behave as on other desktops: Alt + Tab goes back to the window you were in and,
# held, shows your windows to pick from (user/switcher.lua, drawn by the shell); Alt + F4
# closes; a click picks the window you work in, instead of wherever the pointer rests.
# Each part only where it is still Archelon's own: an Alt + Tab or focus setting you
# changed stays as it is.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
binds=$conf/user/binds.lua
input=$conf/user/input.lua
switcher=$conf/user/switcher.lua
[[ -f $binds && ! -L $binds ]] || exit 0
[[ -L $switcher ]] && exit 0
# Already done (a second run): leave switcher.lua and the binds as they are, no new backup.
[[ -f $switcher ]] && grep -q 'user\.switcher' "$binds" && exit 0

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"${LOG:-/dev/null}" 2>&1
}
before=0
hypr_ok || before=$?
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$binds" "$backup/"
[[ -f $input && ! -L $input ]] && cp -a "$input" "$backup/"
[[ -f $switcher ]] && cp -a "$switcher" "$backup/"

install -m 644 "$ARCHELON_ROOT/config/hypr/user/switcher.lua" "$switcher"

python3 - "$binds" "$input" <<'PY'
import os, re, sys
binds, inp = sys.argv[1:3]

s = open(binds).read()
old = ('bind("ALT + Tab", function()\n'
       '  hl.dispatch(hl.dsp.window.cycle_next())\n'
       '  hl.dispatch(hl.dsp.window.bring_to_top())\n'
       'end, "Cycle windows")\n')
new = ('-- Alt + Tab: the most recent window; hold Alt to pick from the list (user/switcher.lua).\n'
       'local switcher = require("user.switcher")\n'
       'bind("ALT + Tab",         function() switcher.step(1) end,  "Switch windows (hold Alt to pick)", { repeating = true })\n'
       'bind("ALT + SHIFT + Tab", function() switcher.step(-1) end, "Switch windows, backwards",         { repeating = true })\n')
f4 = 'bind("ALT + F4",          hl.dsp.window.close(),            "Close window (also Super + Q)")\n'
if "user.switcher" not in s and s.count(old) == 1 and not re.search(r'"ALT \+ SHIFT \+ Tab"', s):
    if not re.search(r'"ALT \+ F4"', s):
        new += f4
    s = s.replace(old, new, 1)
    open(binds, "w").write(s)

if os.path.isfile(inp) and not os.path.islink(inp):
    s = open(inp).read()
    old = "    follow_mouse = 1,   -- focus follows the pointer\n"
    if s.count(old) == 1:
        s = s.replace(old, "    follow_mouse = 2,   -- click a window to work in it; scrolling goes to the one under the pointer\n", 1)
        open(inp, "w").write(s)
PY
info "Alt + Tab shows your windows; Alt + F4 closes; click a window to work in it. Old copies in ${backup/#$HOME/\~}"
if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/binds.lua" "$binds"
    [[ -f $backup/input.lua ]] && cp -a "$backup/input.lua" "$input"
    if [[ -f $backup/switcher.lua ]]; then cp -a "$backup/switcher.lua" "$switcher"; else rm -f "$switcher"; fi
    hypr_ok --reload || true
    warn "Hyprland rejected the new Alt + Tab config; put the old files back"
    exit 1
  fi
fi
