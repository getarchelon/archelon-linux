# shellcheck shell=bash
# scope: system
# Ghostty is the only terminal (the user side: 1797200001-ghostty-only-yours):
#   - archelon-terminal opens Ghostty everywhere; without a graphics card (a virtual
#     machine) it draws with OpenGL from the CPU (Mesa's llvmpipe) instead of opening foot
#   - foot is uninstalled, unless you chose it yourself (foot in ~/.config/archelon/terminal)
#   - the agents' guide says so

bin=${ARCHELON_BIN:-/usr/local/bin}
[[ -L $bin/archelon-terminal ]] || install_root_file system/usr/local/bin/archelon-terminal "$bin/archelon-terminal" 755
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md

if has_cmd pacman; then
  if ! pacman -Q ghostty >/dev/null 2>&1; then
    # From the synced database archelon-update just upgraded against: never a partial upgrade.
    as_root pacman -S --needed --noconfirm ghostty || warn "couldn't install Ghostty; try: pacman -S ghostty"
  fi
  choice=$(tr -d '[:space:]' < "${XDG_CONFIG_HOME:-$HOME/.config}/archelon/terminal" 2>/dev/null || true)
  if [[ $choice = foot ]]; then
    info "terminal: keeping foot, your choice (Settings › Apps › Default apps)"
  elif pacman -Q ghostty >/dev/null 2>&1 && pacman -Q foot >/dev/null 2>&1; then
    as_root pacman -Rns --noconfirm foot || warn "couldn't uninstall foot; try: pacman -Rns foot"
  fi
fi
info "terminal: Ghostty, with or without a graphics card"
