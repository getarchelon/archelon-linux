local o = vim.opt

o.number = true
o.relativenumber = true
o.signcolumn = "yes"          -- room for git and diagnostic marks, so text never shifts
o.cursorline = true
o.termguicolors = true
o.showmode = false            -- lualine shows the mode
o.laststatus = 3              -- one status line for all windows
o.scrolloff = 6
o.sidescrolloff = 8
o.wrap = false
o.splitright = true
o.splitbelow = true

o.mouse = "a"
o.clipboard = "unnamedplus"   -- yank and paste share the desktop clipboard (wl-clipboard)
o.undofile = true
o.swapfile = false
o.updatetime = 250
o.timeoutlen = 400            -- which-key appears after this

o.ignorecase = true
o.smartcase = true
o.inccommand = "split"

o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.smartindent = true

o.list = true
o.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
o.completeopt = { "menuone", "noselect", "popup", "fuzzy" }

vim.diagnostic.config({
  severity_sort = true,
  float = { border = "rounded", source = true },
  virtual_text = { spacing = 2, prefix = "●" },
})

-- A short flash on what was just yanked.
vim.api.nvim_create_autocmd("TextYankPost", {
  group = vim.api.nvim_create_augroup("archelon-yank", { clear = true }),
  callback = function() vim.hl.on_yank({ timeout = 150 }) end,
})
