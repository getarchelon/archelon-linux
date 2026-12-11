# shellcheck shell=bash
# "unknown config key plugin:hyprbars.button_hover_color" after an update: user/classic.lua
# set the buttons' hover colours while the session still had an older titlebars build
# loaded (it can't be unloaded), and Hyprland reports every key that build doesn't know.
# classic.lua now sets them only when the loaded build is 8 or newer (a session started
# after the update). This puts that in your classic.lua, whether or not you edited it;
# only if the lines it changes are gone (you rewrote them) it leaves the file alone.

classic=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/user/classic.lua
[[ -f $classic && ! -L $classic ]] || exit 0
grep -q 'button_hover_color' "$classic" || exit 0
grep -q 'function M.loaded_build' "$classic" && exit 0
has_cmd python3 || exit 0

backup="${XDG_CONFIG_HOME:-$HOME/.config}/archelon-backup/$(date +%Y%m%d-%H%M%S)-hover/hypr/user"
mkdir -p "$backup" && cp -a "$classic" "$backup/"
if python3 - "$classic" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
old = '''  pcall(hl.config, { plugin = { hyprbars = {
    button_hover_color = "rgba(" .. c.text .. "24)",
    close_hover_color = "rgb(e5484d)",
  } } })
'''
new = '''  if (M.loaded_build() or 0) >= 8 then   -- an older build doesn't know these keys
    pcall(hl.config, { plugin = { hyprbars = {
      button_hover_color = "rgba(" .. c.text .. "24)",
      close_hover_color = "rgb(e5484d)",
    } } })
  end
'''
fn = '''-- Which archelon-titlebars build this Hyprland has loaded (hyprbars-<build>.so mapped
-- into it), or nil.
function M.loaded_build()
  local best
  for n in (read("/proc/self/maps") or ""):gmatch("/archelon/titlebars/[^/\\n]+/hyprbars%-(%d+)%.so") do
    best = math.max(best or 0, tonumber(n))
  end
  return best
end

'''
anchor = "-- The theme's colours (what archelon-theme writes), for the bar.\n"
if s.count(old) != 1 or s.count(anchor) != 1:
    sys.exit(3)
s = s.replace(old, new).replace(anchor, fn + anchor)
open(p + ".new", "w").write(s)
EOF
then
  mv -f "$classic.new" "$classic"
  info "titlebars: the buttons' hover colours wait for the new build (no more unknown config key)"
else
  rm -f "$classic.new"
  warn "user/classic.lua was changed, so the button hover keys stay as they are (see $ARCHELON_ROOT/config/hypr/user/classic.lua)"
fi
exit 0
