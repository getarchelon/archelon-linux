# shellcheck shell=bash
# Your part of the move to Archelon Files (the system part: the migration before):
#   - Super + E opens it, when it still opened COSMIC Files (a file manager you chose
#     yourself in user/vars.lua is kept)
#   - folders open in it, when they opened in COSMIC Files or nothing was set

cfg=${XDG_CONFIG_HOME:-$HOME/.config}
# shellcheck source=lib/files.sh
declare -F files_default_for_folders >/dev/null || source "$ARCHELON_ROOT/lib/files.sh"

vars=$cfg/hypr/user/vars.lua
if [[ -f $vars && ! -L $vars ]] && grep -qE '^  fileManager += "cosmic-files",$' "$vars"; then
  sed -i -E 's/^(  fileManager += )"cosmic-files",$/\1"archelon-files",/' "$vars"
  info "Super + E opens Files"
fi
if has_cmd xdg-mime; then
  current=$(xdg-mime query default inode/directory 2>/dev/null)
  case $current in
    ""|com.system76.CosmicFiles.desktop) files_default_for_folders && info "folders open in Files" ;;
  esac
fi
exit 0
