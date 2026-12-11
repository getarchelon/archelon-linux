# shellcheck shell=bash
# Archelon's Neovim config (nvim/ in the repo, see its doc/archelon.txt) for people who
# have none. Sourced by lib/common.sh, and by the migration that brings it to installs
# whose running updater loaded an older lib/common.sh.

# Files Archelon Shell writes into ~/.config/nvim itself (its Neovim colour template):
# a folder holding only these is not a config of your own.
NVIM_GENERATED=(colors/dms.lua lua/lualine/themes/dms.lua)

# Whether ~/.config/nvim holds a config of your own: anything but the shell's colours
# (a link, say to your dotfiles, counts as yours).
nvim_config_is_yours() {
  local dir=$1 f rel g
  [[ -L $dir ]] && return 0
  [[ -d $dir ]] || { [[ -e $dir ]]; return; }
  while IFS= read -r -d '' f; do
    rel=${f#"$dir"/}
    for g in "${NVIM_GENERATED[@]}"; do [[ $rel = "$g" ]] && continue 2; done
    return 0
  done < <(find "$dir" \( -type f -o -type l \) -print0)
  return 1
}

# Copy Archelon's config to ~/.config/nvim when there's none of your own, and turn on the
# shell's Neovim colours so it follows archelon-theme. Yours is never touched.
install_nvim_config() {
  local dest=${XDG_CONFIG_HOME:-$HOME/.config}/nvim src=$ARCHELON_ROOT/nvim
  [[ -f $src/init.lua ]] || return 0
  if nvim_config_is_yours "$dest"; then
    info "Neovim: keeping your config in ${dest/#$HOME/\~}"
    return 0
  fi
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would put Archelon's Neovim config in ${dest/#$HOME/\~}"
    return 0
  fi
  mkdir -p "$dest"
  cp -R "$src/." "$dest/"
  nvim_follow_theme
  info "Neovim: Archelon's config (lazy.nvim, telescope, LSP; :help archelon)"
}

# The shell writes Neovim's colours (colors/dms.lua) only with its Neovim template on.
# Turned on once, when it was never set; switching it off in Settings sticks.
nvim_follow_theme() {
  local settings=${XDG_CONFIG_HOME:-$HOME/.config}/dms/settings.json
  [[ -f $settings ]] || return 0
  python3 - "$settings" <<'PY' || true
import json, os, sys, tempfile
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    sys.exit(0)
if not isinstance(d, dict) or "matugenTemplateNeovim" in d:
    sys.exit(0)
d["matugenTemplateNeovim"] = True
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p), prefix=".settings-")
with os.fdopen(fd, "w") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
os.replace(tmp, p)
PY
}
