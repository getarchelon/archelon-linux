# shellcheck shell=bash
# Settings had no titlebar: the shell's windows are kept bare (the rule in user/classic.lua's
# own_titlebar_rule), and Settings draws nothing of its own to move, maximise or close it
# by. It now gets Archelon's bar, like any app. This adds the rule to your classic.lua,
# whether or not you edited it; only if the line it follows is gone (you rewrote it) it
# leaves the file alone.

classic=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/user/classic.lua
[[ -f $classic && ! -L $classic ]] || exit 0
grep -q 'classic-bar-settings' "$classic" && exit 0
has_cmd python3 || exit 0

backup="${XDG_CONFIG_HOME:-$HOME/.config}/archelon-backup/$(date +%Y%m%d-%H%M%S)-settings-bar/hypr/user"
mkdir -p "$backup" && cp -a "$classic" "$backup/"
if python3 - "$classic" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = '''  pcall(hl.window_rule, { name = "classic-no-bar-shell", match = { class = "^(org\\\\.quickshell|archelon.*)$" }, ["hyprbars:no_bar"] = true })
'''
add = '''  -- Except Settings: a window like any app's (it asks Hyprland for its decorations), with
  -- nothing of its own to move, maximise or close it by. A later rule wins.
  pcall(hl.window_rule, { name = "classic-bar-settings", match = { class = "^archelon\\\\.shell$", title = "^Settings$", float = true },
    ["hyprbars:no_bar"] = false })
'''
if s.count(anchor) != 1:
    sys.exit(3)
s = s.replace(anchor, anchor + add)
open(p + ".new", "w").write(s)
EOF
then
  mv -f "$classic.new" "$classic"
  info "titlebars: Settings has one too"
else
  rm -f "$classic.new"
  warn "user/classic.lua was changed, so Settings keeps no titlebar (see $ARCHELON_ROOT/config/hypr/user/classic.lua)"
fi
exit 0
