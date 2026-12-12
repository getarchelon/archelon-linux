# shellcheck shell=bash
# Your part of the move to foot and zsh (the system part: 1796321798-foot-and-zsh):
#   - Super + Return opens foot, when it still opened Archelon's Ghostty (a terminal you
#     chose yourself in user/vars.lua is kept)
#   - foot's settings and the starship prompt's, unless you have your own
#   - zsh as your login shell, if it was still bash, with a ~/.zshrc that sources
#     Archelon's defaults (an existing ~/.zshrc is kept, with that line added on top)

cfg=${XDG_CONFIG_HOME:-$HOME/.config}
# shellcheck source=lib/terminal.sh
declare -F use_zsh >/dev/null || source "$ARCHELON_ROOT/lib/terminal.sh"

vars=$cfg/hypr/user/vars.lua
if [[ -f $vars && ! -L $vars ]] && grep -qE '^  terminal += "ghostty",$' "$vars"; then
  sed -i -E 's/^(  terminal += )"ghostty",$/\1"foot",/' "$vars"
  info "Super + Return opens foot"
fi
# foot's settings no longer: Ghostty is the terminal again (1797200000-ghostty-only).
if [[ ! -e $cfg/starship.toml ]]; then
  mkdir -p "$cfg"
  cp "$ARCHELON_ROOT/config/starship.toml" "$cfg/starship.toml"
fi
has_cmd zsh && use_zsh
exit 0
