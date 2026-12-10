# shellcheck shell=bash
# Neovim, set up: Archelon's own small config (lazy.nvim, treesitter, telescope, which-key,
# gitsigns, lualine, language servers through Mason; every key in :help archelon), with
# colours that follow archelon-theme. Only when ~/.config/nvim holds no config of yours
# (the colours Archelon Shell writes there don't count); yours is never touched.
# Its plugins download the first time Neovim starts online.

# The updater loaded lib/common.sh before it moved to this release: load what's new.
# shellcheck source=lib/neovim.sh
declare -F install_nvim_config >/dev/null || source "$ARCHELON_ROOT/lib/neovim.sh"
install_nvim_config
exit 0
