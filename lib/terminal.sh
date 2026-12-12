# shellcheck shell=bash
# The terminal (Ghostty, through archelon-terminal) and the shell (zsh with Archelon's
# defaults). Sourced by lib/common.sh, and by the migration that brings them to installs
# whose running updater loaded an older lib/common.sh.

# Root: the command that opens a terminal, and the zsh defaults every ~/.zshrc sources.
install_terminal_files() {
  local bin=${ARCHELON_BIN:-/usr/local/bin} share=${ARCHELON_SHARE:-/usr/share/archelon}
  [[ -L $bin/archelon-terminal ]] || install_root_file system/usr/local/bin/archelon-terminal "$bin/archelon-terminal" 755
  [[ -L $share/zshrc ]] || install_root_file system/usr/share/archelon/zshrc "$share/zshrc"
}

# You: a ~/.zshrc that sources Archelon's defaults (one you already have is kept, with the
# line added at the top if it isn't there), and zsh as your login shell when it was still
# bash or sh. Someone who chose another shell (fish, nushell, ...) keeps it.
use_zsh() {
  local rc=$HOME/.zshrc line='source /usr/share/archelon/zshrc' current zsh
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would make zsh your shell, with Archelon's defaults in ~/.zshrc"
    return 0
  fi
  if [[ ! -f $rc ]]; then
    printf '# Your zsh settings. Archelon'"'"'s defaults first (completion, history, suggestions,\n# syntax colours, the starship prompt); anything below overrides them.\n%s\n\n' "$line" > "$rc"
  elif ! grep -qF "$line" "$rc"; then
    { printf '%s\n' "$line"; cat "$rc"; } > "$rc.archelon" && mv "$rc.archelon" "$rc"
  fi
  zsh=$(command -v zsh 2>/dev/null) || { warn "zsh isn't installed; your shell stays as it is"; return 0; }
  current=$(getent passwd "$USER" 2>/dev/null | cut -d: -f7)
  case ${current##*/} in
    bash|sh|"")
      if as_root usermod -s "$zsh" "$USER"; then
        info "shell: zsh (from your next login; Archelon's defaults in ~/.zshrc)"
      else
        warn "couldn't make zsh your shell; run: chsh -s $zsh"
      fi ;;
    zsh) ;;
    *) info "shell: keeping ${current##*/} (zsh is installed: chsh -s $zsh)" ;;
  esac
  return 0
}
