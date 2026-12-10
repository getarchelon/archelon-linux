-- Keys that work with or without plugins. Plugin keys sit with their plugin
-- (plugins.lua) and language keys in lsp.lua. All of them: :help archelon-keys
local map = function(mode, lhs, rhs, desc) vim.keymap.set(mode, lhs, rhs, { desc = desc, silent = true }) end

map("n", "<Esc>", "<cmd>nohlsearch<cr>", "Clear search highlight")
map("n", "<leader>w", "<cmd>write<cr>", "Save")
map("n", "<leader>q", "<cmd>quit<cr>", "Quit window")
map("n", "<leader>Q", "<cmd>qall<cr>", "Quit Neovim")
map("n", "<leader>e", "<cmd>Explore<cr>", "File explorer (this file's folder)")

-- Windows
map("n", "<C-h>", "<C-w>h", "Window left")
map("n", "<C-j>", "<C-w>j", "Window below")
map("n", "<C-k>", "<C-w>k", "Window above")
map("n", "<C-l>", "<C-w>l", "Window right")
map("n", "<leader>-", "<cmd>split<cr>", "Split below")
map("n", "<leader>|", "<cmd>vsplit<cr>", "Split right")

-- Buffers
map("n", "<S-h>", "<cmd>bprevious<cr>", "Previous buffer")
map("n", "<S-l>", "<cmd>bnext<cr>", "Next buffer")
map("n", "<leader>bd", "<cmd>bdelete<cr>", "Close buffer")

-- Moving lines, keeping the selection while indenting
map("v", "<", "<gv", "Indent left")
map("v", ">", ">gv", "Indent right")
map("v", "J", ":m '>+1<cr>gv=gv", "Move selection down")
map("v", "K", ":m '<-2<cr>gv=gv", "Move selection up")

-- Diagnostics (errors and warnings)
map("n", "<leader>cd", vim.diagnostic.open_float, "Line diagnostics")
map("n", "<leader>cl", vim.diagnostic.setloclist, "All diagnostics in a list")

-- Help
map("n", "<leader>?", "<cmd>help archelon<cr>", "Archelon's keys (:help archelon)")
map("n", "<leader>L", "<cmd>Lazy<cr>", "Plugins (lazy.nvim)")
map("n", "<leader>M", "<cmd>Mason<cr>", "Language servers (Mason)")
