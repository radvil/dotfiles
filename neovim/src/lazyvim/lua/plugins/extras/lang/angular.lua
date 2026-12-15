local angularKit = require("xp.angular-muse")

return {
  recommended = function()
    return LazyVim.extras.wants({
      root = {
        "angular.json",
        "nx.json", --support for nx workspace
      },
    })
  end,

  {
    "nvim-treesitter",
    opts = function(_, opts)
      if type(opts.ensure_installed) == "table" then
        for _, parser in ipairs({ "angular", "scss" }) do
          if not vim.tbl_contains(opts.ensure_installed, parser) then
            table.insert(opts.ensure_installed, parser)
          end
        end
      end
      -- No BufReadPost/BufNewFile treesitter.start() hack here: *.html in
      -- an Angular workspace is detected as `htmlangular` via
      -- vim.filetype.add at the "angularKit" file, so LazyVim's FileType
      -- autocmd starts the `angular` parser through the normal path.
    end,
  },

  -- angularls depends on typescript
  { import = "lazyvim.plugins.extras.lang.typescript" },

  -- LSP Servers
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        angularls = {
          keys = {
            {
              "<leader>cr",
              angularKit.rename_symbol,
              desc = "Rename variable",
            },
          },
          -- No custom root_dir: lspconfig defaults to a single
          -- { "angular.json", "nx.json" } workspace root, so one ngserver
          -- serves the whole monorepo instead of one per Nx project.
        },
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    opts = angularKit.vtsls_options,
  },

  -- formatting
  {
    "conform.nvim",
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      if LazyVim.has_extra("lang.typescript.oxc") then
        opts.formatters_by_ft.htmlangular = { "oxfmt" }
      elseif LazyVim.has_extra("formatting.prettier") then
        opts.formatters_by_ft.htmlangular = { "prettier" }
      end
    end,
  },

  {
    "nvim-mini/mini.icons",
    optional = true,
    opts = {
      file = {
        ["angular.json"] = {
          glyph = "",
          hl = "MiniIconsRed",
        },
      },
      extension = {
        ["module.ts"] = {
          glyph = "",
          hl = "MiniIconsRed",
        },
        ["service.ts"] = {
          glyph = "",
          hl = "MiniIconsYellow",
        },
        ["component.ts"] = {
          glyph = "",
          hl = "MiniIconsAzure",
        },
        ["pipe.ts"] = {
          glyph = "",
          hl = "MiniIconsCyan",
        },
        ["routes.ts"] = {
          glyph = "",
          hl = "MiniIconsGreen",
        },
      },
    },
  },

  -- navigation
  ---@type LazyPlugin
  {
    "wkwk-hehe/Wkwk.NgNav",
    name = "Wkwk.NgNav",
    version = "*",
    dev = false,
    -- Lazy-load on first command instead of `cond`: lazy.nvim resolves
    -- `cond` once at startup (against buffer 0 / cwd), so it either
    -- never loads when you open an Angular file later, or loads eagerly
    -- on every startup. `cmd` stubs defer loading until actually used.
    cmd = { "Atc", "At", "Ah", "Ac", "As", "Ahv", "Acv", "Asv", "Ap", "Aj" },
    opts = {
      workspace = {
        ignored_dirs = {
          "node_modules",
          ".angular",
          "dist",
          ".git",
          ".nx",
        },
      },
      component_files = {
        default_mode = "normal",
        keys = {
          split = "<c-x>",
          vsplit = "<c-v>",
          tab = "<c-t>",
        },
      },
    },
    config = function(opts)
      local mod = require("wkwk.ng-nav")
      local api = mod.Api
      mod.setup(opts)
      -- stylua: ignore start
      local uc = vim.api.nvim_create_user_command
      uc("Atc", api.ViewTypeCheckBlock, { desc = "[Wkwk.NgNav] Display typecheck block under cursor" })
      uc("At", api.GoToComponentTemplate, { desc = "[Wkwk.NgNav] Go to template file" })
      uc("Ah", api.GoToComponentTemplate, { desc = "[Wkwk.NgNav] Go to template file" })
      uc("Ac", api.GoToComponentClass, { desc = "[Wkwk.NgNav] Go to component file" })
      uc("As", api.GoToComponentStylesheet, { desc = "[Wkwk.NgNav] Go to stylesheet file" })
      uc("Ahv", function() api.GoToComponentTemplate({ split = "vsplit" }) end, { desc = "[Wkwk.NgNav] Open template file in vertical split" })
      uc("Acv", function() api.GoToComponentClass({ split = "vsplit" }) end, { desc = "[Wkwk.NgNav] Open component file in vertical split" })
      uc("Asv", function() api.GoToComponentStylesheet({ split = "vsplit" }) end, { desc = "[Wkwk.NgNav] Open stylesheet file in vertical split" })
      uc("Ap", function () api.OpenProjects({ split = "tab split" }) end, { desc = "[Wkwk.NgNav] Select projects" })
      uc("Aj", function () api.GoToComponentFiles({ show_current = true, mode = "normal" }) end, { desc = "[Wkwk.NgNav] Jump to component's files" })
      -- stylua: ignore end
    end,
  },
}
