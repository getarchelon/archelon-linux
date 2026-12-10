-- Everything Neovim downloads (plugins, treesitter parsers, language servers), done in the
-- background a moment after it starts and only when github.com answers. Offline nothing
-- is tried and nothing is said: an Archelon installed from its USB stick opens Neovim
-- with its own colours and keys, and the rest arrives the first time it starts online.
local M = {}

local uv = vim.uv or vim.loop

local function say(msg, level) vim.notify(msg, level or vim.log.levels.INFO, { title = "Archelon" }) end

local function online(cb)
  if vim.fn.executable("curl") == 0 then return cb(false) end
  vim.system({ "curl", "-fsS", "--max-time", "5", "-o", "/dev/null", "https://github.com" }, {},
    function(r) vim.schedule(function() cb(r.code == 0) end) end)
end

-- One Neovim at a time fetches plugins: a lock file younger than ten minutes.
local function take_lock()
  local lock = vim.fn.stdpath("state") .. "/archelon-plugins.lock"
  local st = uv.fs_stat(lock)
  if st and os.time() - st.mtime.sec < 600 then return nil end
  vim.fn.mkdir(vim.fn.fnamemodify(lock, ":h"), "p")
  local f = io.open(lock, "w")
  if not f then return nil end
  f:close()
  return lock
end

local function plugins_missing()
  local ok, config = pcall(require, "lazy.core.config")
  if not ok then return true end
  for _, p in pairs(config.plugins) do
    if not (p._ and p._.installed) then return true end
  end
  return false
end

-- lazy.nvim (cloned first when it isn't here), then every plugin, in a separate headless
-- Neovim so this one isn't disturbed. They are used from the next start.
local function install_plugins(lazypath)
  local lock = take_lock()
  if not lock then return end
  local function done(ok)
    os.remove(lock)
    if ok then say("Plugins installed. Restart Neovim to use them.")
    else say("Couldn't download every plugin; Neovim tries again next time it starts online.", vim.log.levels.WARN) end
  end
  local function headless()
    vim.system({ vim.v.progpath, "--headless", "+Lazy! install", "+qa" }, {},
      function(r) vim.schedule(function() done(r.code == 0) end) end)
  end
  if uv.fs_stat(lazypath) then return headless() end
  say("Downloading Neovim's plugins in the background…")
  vim.system({ "git", "clone", "--quiet", "--filter=blob:none", "--branch=stable",
    "https://github.com/folke/lazy.nvim.git", lazypath }, {}, function(r)
    vim.schedule(function()
      if r.code == 0 then headless() else vim.fn.delete(lazypath, "rf"); done(false) end
    end)
  end)
end

local function parsers_missing()
  local ok, ts = pcall(require, "nvim-treesitter")
  if not ok or not ts.get_installed or vim.fn.executable("tree-sitter") == 0 then return {} end
  local have, out = {}, {}
  for _, p in ipairs(ts.get_installed()) do have[p] = true end
  for _, p in ipairs(vim.g.archelon_parsers or {}) do
    if not have[p] then table.insert(out, p) end
  end
  return out
end

local function install_servers(pkgs)
  local ok, registry = pcall(require, "mason-registry")
  if not ok then return end
  registry.refresh(function()
    for _, name in ipairs(pkgs) do
      local found, pkg = pcall(registry.get_package, name)
      if found and not pkg:is_installed() then
        pkg:install():once("closed", vim.schedule_wrap(function()
          if pkg:is_installed() then
            require("archelon.lsp").enable_available()
            -- Start it for files already open.
            vim.cmd("silent! doautoall FileType")
          end
        end))
      end
    end
  end)
end

function M.setup(lazypath)
  if #vim.api.nvim_list_uis() == 0 then return end   -- not in the headless installer itself
  vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    callback = function()
      vim.defer_fn(function()
        local need_plugins = plugins_missing()
        local parsers = need_plugins and {} or parsers_missing()
        local servers = need_plugins and {} or require("archelon.lsp").missing()
        if not need_plugins and #parsers == 0 and #servers == 0 then return end
        online(function(up)
          if not up then return end
          if need_plugins then return install_plugins(lazypath) end
          if #parsers > 0 then pcall(function() require("nvim-treesitter").install(parsers) end) end
          if #servers > 0 then install_servers(servers) end
        end)
      end, 1500)
    end,
  })
end

return M
