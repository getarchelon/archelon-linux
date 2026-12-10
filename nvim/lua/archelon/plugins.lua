-- The plugins, for lazy.nvim. Kept to what earns its place; add your own here.
-- Nothing downloads at startup: online.lua installs what is missing when there is
-- internet, in the background.

-- Parsers for highlighting and indenting; online.lua installs them (they need tree-sitter's CLI).
local parsers = {
  "bash", "c_sharp", "css", "diff", "git_rebase", "gitcommit", "go", "gomod", "html", "javascript",
  "json", "lua", "markdown", "markdown_inline", "python", "query", "regex", "rust", "toml", "tsx",
  "typescript", "vim", "vimdoc", "yaml",
}

return {
  -- Colours. The shell writes colors/dms.lua from archelon-theme; it needs base46 (colors.lua).
  { "duxlabs-dev/base46", lazy = false, priority = 1000, opts = {} },

  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false,
    build = ":TSUpdate",
    init = function() vim.g.archelon_parsers = parsers end,
    config = function()
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("archelon-treesitter", { clear = true }),
        callback = function(ev)
          -- Only where the parser is installed; elsewhere Vim's own syntax stays.
          if pcall(vim.treesitter.start, ev.buf) then
            vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },

  {
    "nvim-telescope/telescope.nvim",
    cmd = "Telescope",
    dependencies = {
      "nvim-lua/plenary.nvim",
      { "nvim-telescope/telescope-fzf-native.nvim", build = "make", cond = vim.fn.executable("make") == 1 },
    },
    keys = {
      { "<leader><leader>", "<cmd>Telescope find_files<cr>", desc = "Find files" },
      { "<leader>ff", "<cmd>Telescope find_files<cr>", desc = "Find files" },
      { "<leader>fg", "<cmd>Telescope live_grep<cr>", desc = "Search text (ripgrep)" },
      { "<leader>fw", "<cmd>Telescope grep_string<cr>", desc = "Search the word under the cursor" },
      { "<leader>fb", "<cmd>Telescope buffers<cr>", desc = "Open buffers" },
      { "<leader>fr", "<cmd>Telescope oldfiles<cr>", desc = "Recent files" },
      { "<leader>fh", "<cmd>Telescope help_tags<cr>", desc = "Help" },
      { "<leader>fk", "<cmd>Telescope keymaps<cr>", desc = "Keys" },
      { "<leader>fd", "<cmd>Telescope diagnostics<cr>", desc = "Diagnostics" },
      { "<leader>f/", "<cmd>Telescope current_buffer_fuzzy_find<cr>", desc = "Search this file" },
      { "<leader>fs", "<cmd>Telescope lsp_document_symbols<cr>", desc = "Symbols in this file" },
      { "<leader>gc", "<cmd>Telescope git_commits<cr>", desc = "Git commits" },
      { "<leader>gs", "<cmd>Telescope git_status<cr>", desc = "Git changed files" },
    },
    config = function()
      local telescope = require("telescope")
      telescope.setup({
        defaults = {
          -- fd and ripgrep come with Archelon; hidden files are listed, .git isn't.
          file_ignore_patterns = { "^.git/" },
          vimgrep_arguments = { "rg", "--color=never", "--no-heading", "--with-filename", "--line-number",
            "--column", "--smart-case", "--hidden", "--glob=!.git/" },
        },
        pickers = { find_files = { find_command = { "fd", "--type", "f", "--hidden", "--exclude", ".git" } } },
      })
      pcall(telescope.load_extension, "fzf")
    end,
  },

  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      preset = "modern",
      spec = {
        { "<leader>b", group = "buffer" },
        { "<leader>c", group = "code" },
        { "<leader>f", group = "find" },
        { "<leader>g", group = "git" },
        { "<leader>h", group = "git hunk" },
      },
    },
  },

  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      on_attach = function(buf)
        local gs = require("gitsigns")
        local map = function(mode, lhs, rhs, desc) vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc }) end
        map("n", "]h", function() gs.nav_hunk("next") end, "Next git hunk")
        map("n", "[h", function() gs.nav_hunk("prev") end, "Previous git hunk")
        map("n", "<leader>hs", gs.stage_hunk, "Stage hunk")
        map("n", "<leader>hr", gs.reset_hunk, "Reset hunk")
        map("n", "<leader>hS", gs.stage_buffer, "Stage file")
        map("n", "<leader>hp", gs.preview_hunk, "Preview hunk")
        map("n", "<leader>hb", function() gs.blame_line({ full = true }) end, "Blame line")
        map("n", "<leader>hd", gs.diffthis, "Diff against the index")
      end,
    },
  },

  {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    config = function()
      require("lualine").setup({
        options = {
          -- The shell's theme for lualine, when the colours came from archelon-theme.
          theme = vim.g.colors_name == "dms" and pcall(require, "lualine.themes.dms") and "dms" or "auto",
          globalstatus = true,
          section_separators = "",
          component_separators = "│",
        },
        sections = {
          lualine_b = { "branch", "diff", "diagnostics" },
          lualine_c = { { "filename", path = 1 } },
          lualine_x = { "lsp_status", "filetype" },
        },
      })
    end,
  },

  -- Language servers: Mason installs them, lspconfig knows how to start each (lsp.lua).
  { "neovim/nvim-lspconfig", lazy = false },
  { "mason-org/mason.nvim", lazy = false, opts = { ui = { border = "rounded" } } },
}
