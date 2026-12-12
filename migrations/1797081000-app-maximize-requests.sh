# shellcheck shell=bash
# Double-clicking an app's own titlebar (CommandSlate, Chrome, GTK apps) did nothing, or
# drew the window in from its edges without resizing it. Hyprland tells every app it is
# maximised already, so the app asks to unmaximise, and user/classic.lua had a rule that
# ignored those requests for tiled windows; Hyprland reads that rule only when a window
# opens, so it also stuck to windows that floated later (the Classic desktop). The
# requests now reach Hyprland everywhere, which toggles maximised, like Archelon's own
# bar. This puts that in your classic.lua, whether or not you edited it; only if the
# line it changes is gone (you rewrote it) it leaves the file alone.

classic=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/user/classic.lua
[[ -f $classic && ! -L $classic ]] || exit 0
grep -q 'name = "classic-tiled-no-maximize", match = { float = false }, suppress_event = "maximize" })' "$classic" || exit 0
has_cmd python3 || exit 0

backup="${XDG_CONFIG_HOME:-$HOME/.config}/archelon-backup/$(date +%Y%m%d-%H%M%S)-maximize/hypr/user"
mkdir -p "$backup" && cp -a "$classic" "$backup/"
if python3 - "$classic" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
old_comment = '''-- Apps' own maximise requests reach Hyprland only from floating windows: a tiled window's
-- size is the layout's. (user/rules.lua's rule ignores them everywhere; this replaces it.)
'''
new_comment = '''-- Apps' own maximise requests reach Hyprland from every window, floating or tiled: a
-- double-click on an app's own titlebar (Chrome, Electron, GTK) maximises it, and the
-- next one gives it back its size, like Archelon's own bar. Hyprland tells every app it
-- is maximised already (so none draws shadows), so apps ask to unmaximise as often as to
-- maximise; Hyprland takes either as "toggle". Ignoring them left the app redrawn as
-- restored, drawn in from its edges, at the same size. A rule can't ignore them for tiled
-- windows only: suppress_event is read once, when a window opens, and stays with it.
-- (user/rules.lua's rule ignores them everywhere; this turns it off.)
'''
old_rule = '''  pcall(hl.window_rule, { name = "classic-tiled-no-maximize", match = { float = false }, suppress_event = "maximize" })
'''
new_rule = '''  -- What earlier versions added, still in a session that reloads into this one.
  pcall(hl.window_rule, { name = "classic-tiled-no-maximize", match = { float = false },
    suppress_event = "maximize", enabled = false })
'''
if s.count(old_rule) != 1:
    sys.exit(3)
s = s.replace(old_rule, new_rule)
if s.count(old_comment) == 1:
    s = s.replace(old_comment, new_comment)
open(p + ".new", "w").write(s)
EOF
then
  mv -f "$classic.new" "$classic"
  info "windows: double-clicking an app's own titlebar maximises it and gives it back its size"
else
  rm -f "$classic.new"
  warn "user/classic.lua was changed, so apps' maximise requests stay as they are (see $ARCHELON_ROOT/config/hypr/user/classic.lua)"
fi
exit 0
