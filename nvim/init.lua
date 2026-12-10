-- Archelon's Neovim: small and curated. Every key is in one help file: :help archelon
--
-- This folder is yours now: change anything. Archelon copied it to ~/.config/nvim once
-- (only because you had no Neovim config) and never touches it again. The original is
-- in the Archelon repo, nvim/, if you want to compare.
--
--   lua/archelon/options.lua   editor settings
--   lua/archelon/keymaps.lua   keys that don't belong to a plugin
--   lua/archelon/online.lua    downloads (plugins, parsers, language servers), only when online
--   lua/archelon/colors.lua    colours from archelon-theme, live
--   lua/archelon/lsp.lua       language servers through Mason
--   lua/archelon/plugins.lua   the plugin list (lazy.nvim)

vim.g.mapleader = " "
vim.g.maplocalleader = " "

require("archelon.options")
require("archelon.keymaps")

-- The help file (:help archelon): its tags are made here, next to it, the first time.
local doc = vim.fn.stdpath("config") .. "/doc"
if vim.fn.isdirectory(doc) == 1 and vim.fn.filereadable(doc .. "/tags") == 0 then
  pcall(vim.cmd.helptags, doc)
end

-- Plugins: lazy.nvim, when it is here. A first launch without internet (an Archelon
-- installed from its USB stick) starts with none of them, quietly; they download in the
-- background the first time Neovim starts online.
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if (vim.uv or vim.loop).fs_stat(lazypath) then
  vim.opt.rtp:prepend(lazypath)
  require("lazy").setup(require("archelon.plugins"), {
    -- Never clone at startup: offline that is a wall of errors. online.lua fills the gaps.
    install = { missing = false },
    checker = { enabled = false },
    change_detection = { enabled = false },
    rocks = { enabled = false },
    ui = { border = "rounded" },
    performance = { rtp = { disabled_plugins = { "gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin" } } },
  })
end

require("archelon.colors").setup()
require("archelon.lsp").setup()
require("archelon.online").setup(lazypath)
