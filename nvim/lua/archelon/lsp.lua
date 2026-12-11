-- Language servers for the languages Archelon's developer menu installs. Mason
-- downloads each one (online.lua, in the background) once the language's own tools are
-- on this machine: Node for TypeScript, Go for gopls, .NET for C#, and so on. A server
-- you installed yourself (on PATH) is used as it is.
local M = {}

-- lspconfig name = { Mason package, the program it runs, what Mason needs to install it }
M.servers = {
  ts_ls         = { pkg = "typescript-language-server", exe = "typescript-language-server", needs = "npm" },
  basedpyright  = { pkg = "basedpyright", exe = "basedpyright-langserver", needs = "python3" },
  gopls         = { pkg = "gopls", exe = "gopls", needs = "go" },
  rust_analyzer = { pkg = "rust-analyzer", exe = "rust-analyzer", needs = "cargo" },
  csharp_ls     = { pkg = "csharp-language-server", exe = "csharp-ls", needs = "dotnet" },
  lua_ls        = { pkg = "lua-language-server", exe = "lua-language-server" },
}

local enabled = {}

-- Turn on every server whose program is here (Mason's bin folder is on PATH by now).
function M.enable_available()
  for name, s in pairs(M.servers) do
    if not enabled[name] and vim.fn.executable(s.exe) == 1 then
      enabled[name] = true
      pcall(vim.lsp.enable, name)
    end
  end
end

-- Servers Mason should install: the language's tools are here, the server isn't.
function M.missing()
  local out = {}
  for _, s in pairs(M.servers) do
    if vim.fn.executable(s.exe) == 0 and (not s.needs or vim.fn.executable(s.needs) == 1) then
      table.insert(out, s.pkg)
    end
  end
  table.sort(out)
  return out
end

local function on_attach(ev)
  local buf = ev.buf
  local client = vim.lsp.get_client_by_id(ev.data.client_id)
  local map = function(mode, lhs, rhs, desc) vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc }) end
  local telescope = function(picker, fallback)
    return function()
      local ok, builtin = pcall(require, "telescope.builtin")
      if ok then builtin[picker]() else fallback() end
    end
  end
  map("n", "gd", telescope("lsp_definitions", vim.lsp.buf.definition), "Go to definition")
  map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
  map("n", "gr", telescope("lsp_references", vim.lsp.buf.references), "References")
  map("n", "gI", telescope("lsp_implementations", vim.lsp.buf.implementation), "Implementations")
  map("n", "gy", telescope("lsp_type_definitions", vim.lsp.buf.type_definition), "Type definition")
  map("n", "K", function() vim.lsp.buf.hover({ border = "rounded" }) end, "Hover documentation")
  map("i", "<C-s>", function() vim.lsp.buf.signature_help({ border = "rounded" }) end, "Signature help")
  map("n", "<leader>cr", vim.lsp.buf.rename, "Rename symbol")
  map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, "Code action")
  map({ "n", "v" }, "<leader>cf", function() vim.lsp.buf.format({ async = true }) end, "Format")
  -- Completion as you type, from the server (Neovim's own; Ctrl + Y accepts).
  if client and client:supports_method("textDocument/completion") then
    vim.lsp.completion.enable(true, client.id, buf, { autotrigger = true })
  end
end

function M.setup()
  if vim.fn.has("nvim-0.11") == 0 then return end
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("archelon-lsp", { clear = true }),
    callback = on_attach,
  })
  vim.lsp.config("lua_ls", {
    settings = { Lua = { workspace = { checkThirdParty = false }, diagnostics = { globals = { "vim" } } } },
  })
  M.enable_available()
end

return M
