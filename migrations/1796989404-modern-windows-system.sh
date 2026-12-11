# shellcheck shell=bash
# scope: system
# Floating windows, modernised (the user side: 1796989405-modern-windows):
#   - archelon-titlebars 8: quiet icon buttons with a soft hover, close turning red, and
#     `prepare`, which builds the titlebars at login so the first floating window
#     already has one
#   - archelon-session: runs that at each login
#   - Ghostty preinstalled again, and archelon-terminal choosing it with a graphics card
#     (foot otherwise); apps that run in a terminal (Neovim) open in it
#   - the agents' guide, for all of the above and the Hyprland update gate

bin=${ARCHELON_BIN:-/usr/local/bin}
for f in archelon-titlebars archelon-session archelon-terminal; do
  [[ -L $bin/$f ]] || install_root_file "system/usr/local/bin/$f" "$bin/$f" 755
done
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
if has_cmd pacman && ! pacman -Q ghostty >/dev/null 2>&1; then
  # From the synced database archelon-update just upgraded against: never a partial upgrade.
  as_root pacman -S --needed --noconfirm ghostty || warn "couldn't install Ghostty; try: pacman -S ghostty"
fi
info "floating windows: new titlebars, built at login; Ghostty installed"
