# shellcheck shell=bash
# The titlebar's tile button tiled the window, and a tiled window has no bar: the bar went
# with the button that would bring it back. The bar now has close, maximise and minimise;
# tiling stays on Super + T (one window) and Super + L (the workspace). This takes the
# button out of your classic.lua, whether or not you edited it; only if the line it
# removes is gone (you rewrote it) it leaves the file alone. Takes effect at the next
# config reload (Hyprland adds the buttons again then).

classic=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/user/classic.lua
[[ -f $classic && ! -L $classic ]] || exit 0
grep -q 'button(M.ICONS.tile,' "$classic" || exit 0
has_cmd python3 || exit 0

backup="${XDG_CONFIG_HOME:-$HOME/.config}/archelon-backup/$(date +%Y%m%d-%H%M%S)-tile-button/hypr/user"
mkdir -p "$backup" && cp -a "$classic" "$backup/"
if python3 - "$classic" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
line = '''    button(M.ICONS.tile, [[hyprctl eval 'require("user.classic").tile_window()']])
'''
if s.count(line) != 1:
    sys.exit(3)
s = s.replace(line, "")
pairs = [
    ('''    -- Right to left: close, maximise, tile, minimise. A tiled window has no bar, so the
    -- way back to floating is Super + T (or the workspace, Super + L).
''', '''    -- Right to left: close, maximise, minimise, the three every desktop has. No tile
    -- button: a tiled window has no bar, so one tiled from its bar lost the bar and the
    -- way back with it. Tiling is Super + T (this window) or Super + L (the workspace).
'''),
    ("-- buttons as thin icons (close, maximise, tile, minimise from the right). Pointing at\n",
     "-- buttons as thin icons (close, maximise, minimise from the right). Pointing at\n"),
    ('''--   - Every floating window, on any workspace, has a titlebar: close, maximise, tile and
--     minimise.''', '''--   - Every floating window, on any workspace, has a titlebar: close, maximise and
--     minimise.'''),
    ("-- The titlebar's tile button: this window tiles, even on a floating workspace.\n",
     "-- This window tiles, even on a floating workspace. (The titlebar's tile button did this;\n"
     "-- a bar from before it went, still in a running session, can call it.)\n"),
]
for old, new in pairs:
    if s.count(old) == 1:
        s = s.replace(old, new)
open(p + ".new", "w").write(s)
EOF
then
  mv -f "$classic.new" "$classic"
  info "titlebars: close, maximise and minimise (tiling is Super + T, or Super + L for the workspace)"
else
  rm -f "$classic.new"
  warn "user/classic.lua was changed, so its titlebar buttons stay as they are (see $ARCHELON_ROOT/config/hypr/user/classic.lua)"
fi
exit 0
