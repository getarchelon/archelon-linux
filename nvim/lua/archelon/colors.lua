-- Colours that follow archelon-theme. Archelon Shell writes colors/dms.lua (and
-- lua/lualine/themes/dms.lua) into this folder from the theme's accent whenever it
-- changes (its Neovim template, on in Archelon); that colorscheme tints a base46 theme
-- towards the accent and reloads itself when the theme or light/dark mode changes.
-- Without base46 or the generated file yet (offline first launch), a built-in scheme.
local M = {}

local function dms_ready()
  local file = vim.fn.stdpath("config") .. "/colors/dms.lua"
  if vim.fn.filereadable(file) == 0 then return false end
  local ok, base46 = pcall(require, "base46")
  return ok and type(base46) == "table" and base46._DMS_SUPPORT and true or false
end

function M.setup()
  if dms_ready() and pcall(vim.cmd.colorscheme, "dms") then return end
  vim.o.background = "dark"
  pcall(vim.cmd.colorscheme, "habamax")
end

return M
