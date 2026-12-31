return {
  "wkwk-hehe/lovi.nvim",
  name = "Wkwk.Lovi",
  main = "lovi",
  -- enabled = false,
  dev = true,
  lazy = false,
  priority = 9997,
  opts = function()
    local state_dir = (vim.env.XDG_STATE_HOME or vim.fn.expand("~/.local/state")) .. "/lovi-theme"
    local state_file = state_dir .. "/current"
    local trans_file = state_dir .. "/transparent"
    local default_variant = "corrupted"
    local variant = default_variant
    if vim.uv.fs_stat(state_file) then
      local lines = vim.fn.readfile(state_file)
      if lines[1] and lines[1] ~= "" then
        variant = vim.trim(lines[1])
      end
    end
    local default_transparent = true
    local transparent = default_transparent
    if vim.uv.fs_stat(trans_file) then
      local lines = vim.fn.readfile(trans_file)
      if lines[1] == "true" then
        transparent = true
      elseif lines[1] == "false" then
        transparent = false
      end
    end
    return {
      variant = variant,
      style = "balanced",
      transparent = transparent,
      dim_inactive = true,
      terminal_colors = true,
      cache = false,
      on_highlights = nil,
      syntax_attributes = {
        comments = { italic = true },
        keywords = { bold = false, italic = true },
        types = { bold = false },
      },
      integrations = {},
      palette_overrides = {},
      palette_overrides_by_variant = {},
      token_overrides = {},
      token_overrides_by_variant = {},
      overrides = {},
      overrides_by_variant = {
        -- fuoco = {
        --   SnacksPickerListCursorLine = { bg = "ui.cursorline" },
        -- },
      },
      theme_editor = {
        enabled = true,
        split_side = "right",
        min_width = 80,
        lua_indent = 2,
        confirm_quit = true,
        validation_timeout = 2,
        keymaps = {
          quit = "q",
          export = "<Leader>X",
          restore = "<leader>r",
          validate = "<Leader><cr>",
          copy_palette = "<leader>y",
        },
      },
    }
  end,

  config = function(_, opts)
    local lovi = require("lovi")
    lovi.setup(opts)

    lovi.on("after_apply", function(context)
      local variant = context.configuration.variant

      -- kitty
      local kitty_theme = vim.fn.expand("~/.config/kitty/themes/lovi-" .. variant .. ".conf")
      if vim.fn.executable("kitty") == 1 and vim.uv.fs_stat(kitty_theme) then
        local socket = vim.env.KITTY_LISTEN_ON
        if not socket or socket == "" then
          local matches = vim.fn.glob("/tmp/kitty-*", false, true)
          if #matches > 0 then
            socket = "unix:" .. matches[1]
          end
        end
        if socket and socket ~= "" then
          vim.system({ "kitty", "@", "--to", socket, "set-colors", "--all", kitty_theme }, { detach = true })
        end
      end

      -- tmux
      if vim.fn.executable("tmux") == 1 and vim.env.TMUX and vim.env.TMUX ~= "" then
        local tmux_dir = vim.fn.expand("~/.config/tmux")
        local tmux_theme = tmux_dir .. "/lovi-" .. variant .. ".conf"
        if not vim.uv.fs_stat(tmux_theme) then
          local ok, tmux_config = pcall(function()
            return require("lovi.extras.tmux").generate(variant)
          end)
          if ok and tmux_config then
            vim.fn.mkdir(tmux_dir, "p")
            vim.fn.writefile(vim.split(tmux_config, "\n", { trimempty = true }), tmux_theme)
          end
        end
        if vim.uv.fs_stat(tmux_theme) then
          vim.system({ "tmux", "source-file", tmux_theme, ";", "refresh-client" }, { detach = true })
        end
      end
    end)
  end,
}
