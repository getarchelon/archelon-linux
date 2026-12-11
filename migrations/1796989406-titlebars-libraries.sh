# shellcheck shell=bash
# Titlebars after a library update: Hyprland refuses a plugin built against other
# versions of its libraries (aquamarine, hyprutils, hyprgraphics, hyprcursor, hyprlang),
# and those update without a new Hyprland commit, so the titlebars kept an old build
# that failed to load, with a notice at every login. archelon-titlebars (installed by
# 1796989404-modern-windows-system) now notes the versions a build was made with; this
# has user/classic.lua load a build only if they still match, and ask for a new one if
# not. A classic.lua 1796989405 replaced has it already; in one you edited, only
# plugin_path changes (and it looks for titlebars build 8, the one now built), the rest stays.

classic=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/user/classic.lua
new=$ARCHELON_ROOT/config/hypr/user/classic.lua
[[ -f $classic && ! -L $classic && -f $new ]] || exit 0
grep -q '^function M.libs()' "$classic" && exit 0
ret='  return read(path) ~= nil and path or nil, path'
pathre='^  local path = data \.\. "/archelon/titlebars/" \.\. commit \.\. "/hyprbars-[0-9]+\.so"$'
if [[ $(grep -cxF "$ret" "$classic") != 1 || $(grep -cxF 'function M.plugin_path()' "$classic") != 1 \
   || $(grep -cE "$pathre" "$classic") != 1 ]]; then
  warn "user/classic.lua was changed, so titlebars aren't built again after a library update (see $new)"
  exit 0
fi
# The new lines, from Archelon's own classic.lua.
block=$(sed -n '/^-- Hyprland also refuses a plugin/,/^function M.plugin_path()/{/^function M.plugin_path()/d;p}' "$new")
pathline=$(grep -E "$pathre" "$new")
[[ -n $block && -n $pathline ]] || exit 0
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)-titlebars/hypr/user"
mkdir -p "$backup"
cp -a "$classic" "$backup/"
# ENVIRON, not -v: awk would read the Lua's \n as a line break.
BLOCK=$block RET=$ret PATHLINE=$pathline awk '
  $0 == "function M.plugin_path()" { print ENVIRON["BLOCK"]; print "" }
  $0 == ENVIRON["RET"] { print "  return (read(path) ~= nil and fresh(path)) and path or nil, path"; next }
  /^  local path = data \.\. "\/archelon\/titlebars\/" \.\. commit \.\. "\/hyprbars-[0-9]+\.so"$/ { print ENVIRON["PATHLINE"]; next }
  { print }' "$backup/classic.lua" >"$classic.new" && mv -f "$classic.new" "$classic"
info "titlebars: built again after a Hyprland library update"
