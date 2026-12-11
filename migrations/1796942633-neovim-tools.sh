# shellcheck shell=bash
# scope: system
# What Archelon's Neovim config (1796942636-neovim-config) downloads its parts with:
# tree-sitter's CLI for the highlighting parsers, unzip for Mason's language servers.

if has_cmd pacman; then
  need=()
  for p in tree-sitter-cli unzip; do pacman -Q "$p" >/dev/null 2>&1 || need+=("$p"); done
  ((${#need[@]} == 0)) || as_root pacman -S --needed --noconfirm "${need[@]}" \
    || warn "Neovim: couldn't install ${need[*]} (highlighting parsers or some language servers won't install)"
fi
exit 0
