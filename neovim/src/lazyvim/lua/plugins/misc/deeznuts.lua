return {
  "radvil/deeznuts.nvim",
  dev = true,
  name = "Wkwk.Donut",
  main = "deeznuts",
  cmd = { "Deeznuts", "DeeznutsToggle", "DeeznutsCycle" },
  keys = {
    {
      "<A-Up>",
      "<cmd>Deeznuts move up 1<cr>",
      mode = "n",
      desc = "Deeznuts move it up",
    },
    {
      "<A-Down>",
      "<cmd>Deeznuts move down 1<cr>",
      mode = "n",
      desc = "Deeznuts move it down",
    },
    {
      "<A-Left>",
      "<cmd>Deeznuts move left 8<cr>",
      mode = "n",
      desc = "Deeznuts move it left side",
    },
    {
      "<A-Right>",
      "<cmd>Deeznuts move right 8<cr>",
      mode = "n",
      desc = "Deeznuts move it right side",
    },

    {
      "<S-Up>",
      "<cmd>DeeznutsCycle size bigger<cr>",
      mode = "n",
      desc = "Deeznuts bigger",
    },
    {
      "<S-Down>",
      "<cmd>DeeznutsCycle size smaller<cr>",
      mode = "n",
      desc = "Deeznuts smaller",
    },
  },
  opts = function()
    return {
      fps = 55,
      k2 = 4,
      speed_a = 0.02,
      speed_b = 0.01,
      margin_x = 2,
      margin_y = 1,

      performance = {
        quality = "high", -- "auto" | "ultra-low" | "low" | "normal"
        use_reciprocal_lut = true, -- Faster 1/z (default: true)
        early_culling = true, -- Skip off-screen samples (default: true)
      },

      size = {
        width = 90,
        height = 35,
        scale = 0.85,
        step_width = 4,
        step_height = 2,
        min_width = 24,
        min_height = 12,
        max_width = nil,
      },

      colors = {
        fade_level = { initial = 0.0, toggled = 0.5 },
        palette_speed = 4.0,
        palette_spread = 3.5,
        palette_steps = 60,
        palette_presets = function()
          return {
            {
              name = "Lovi",
              hl_groups = { "Function", "Keyword", "Type" },
              hex = { "#ff0000", "#ffff00", "#00ff00", "#0000ff" },
            },
            {
              name = "Synthwave",
              hex = { "#ff2a6d", "#05d9e8", "#7700a6" },
              hl_groups = vim.NIL,
            },
            {
              name = "Syntax Theme",
              hex = vim.NIL,
              hl_groups = { "String", "Function", "Special" },
            },
          }
        end,
      },

      float_mode = {
        focusable = true,
        border = "single",
        title = "Deeznuts.nvim",
        paused_title = "Deeznuts [PAUSED] ",
      },

      background_mode = {
        corner = "center",
        adapt_syntax = true,
        winblend = 100,
        offset_x = 0,
        offset_y = 0,
        scale = 0.85,
        margin_x = 0,
        margin_y = 0,
        notify = false,
        notification_duration = 2000,
        exclude_filetypes = { "help" },
      },
    }
  end,
}
