# shellcheck shell=bash
# scope: system
# The terminal is foot now, and the shell zsh. foot draws on the CPU, so it needs no
# OpenGL and is as quick in a virtual machine as on a laptop; Ghostty needed OpenGL 4.3,
# which virtual GPUs (a Mac's VM among them) don't have. This brings foot and zsh with its
# plugins and the starship prompt, archelon-terminal (what Update, Fingerprint, plugins and
# Settings buttons open), Archelon's zsh defaults, and the launcher entries that use it.
# Ghostty stays installed if it is: remove it with  pacman -Rns ghostty  if you like.
# Your own part (Super + Return, ~/.zshrc, your login shell): 1796321799-foot-and-zsh-yours.

bin=${ARCHELON_BIN:-/usr/local/bin}
apps=${ARCHELON_APPLICATIONS:-/usr/local/share/applications}
tidy=${ARCHELON_TIDY:-/usr/local/lib/archelon/tidy-launcher}
# The updater loaded lib/common.sh before it moved to this release: load what's new.
# shellcheck source=lib/terminal.sh
declare -F install_terminal_files >/dev/null || source "$ARCHELON_ROOT/lib/terminal.sh"

if has_cmd pacman; then
  need=()
  # foot no longer: Ghostty is the terminal again (1797200000-ghostty-only).
  for p in zsh zsh-completions zsh-autosuggestions zsh-syntax-highlighting starship; do
    pacman -Q "$p" >/dev/null 2>&1 || need+=("$p")
  done
  ((${#need[@]} == 0)) || as_root pacman -S --needed --noconfirm "${need[@]}"
fi
install_terminal_files
[[ -L $bin/archelon-plugin-create ]] || install_root_file system/usr/local/bin/archelon-plugin-create "$bin/archelon-plugin-create" 755
for f in archelon-update.desktop archelon-fingerprint.desktop; do
  [[ -L $apps/$f ]] || install_root_file "system/usr/local/share/applications/$f" "$apps/$f"
done
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
if [[ ! -L $tidy ]]; then
  install_root_file system/usr/local/lib/archelon/tidy-launcher "$tidy" 755
  as_root "$tidy"
fi
info "terminal: foot (archelon-terminal), with zsh"
