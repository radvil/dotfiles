return {
  {
    "wkwk-hehe/lovi",
    name = "Wkwk.Lovi",
    main = "lovi",
    -- enabled = false,
    dev = true,
    lazy = false,
    priority = 9997,
    opts = {
      variant = "victor",
      style = "balanced",
      transparent = false,
      dim_inactive = true,
      terminal_colors = true,
      cache = true,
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
        contrast_guard = false,
        validation_timeout = 2,
        keymaps = {
          quit = "q",
          export = "<Leader>X",
          restore = "<leader>r",
          validate = "<Leader><cr>",
          copy_palette = "<leader>y",
        },
      },
    },
  },

  {
    "wkwk-hehe/donut",
    dev = true,
    name = "Wkwk.Donut",
    main = "donut",
    cmd = { "Donut", "DonutStop" },
    opts = function()
      return {
        width = 90,
        height = 35,
        fps = 60,
        k2 = 4,
        speed_a = 0.02,
        speed_b = 0.01,
        border = "rounded",
        margin = nil,
        color_speed = 3.0,
        colors = {
          "#ff6b6b",
          "#4ecdc4",
          "#ffe66d",
        },
      }
    end,
  },
}
