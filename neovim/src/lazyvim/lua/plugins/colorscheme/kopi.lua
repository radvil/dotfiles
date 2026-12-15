return {
  "wkwk-hehe/kopi",
  name = "Wkwk.Kopi",
  main = "kopi",
  priority = 9999,
  dev = true,
  lazy = false,
  opts = {
    cache = true,
    variant = "murphy",
    style = "balanced",
    transparent = false,
    dim_inactive = true,
    terminal_colors = true,
    syntax_attributes = {
      comments = { italic = true },
      keywords = { bold = true },
      types = { bold = true },
    },
    integrations = {},
    palette_overrides = {},
    palette_overrides_by_variant = {},
    token_overrides = {},
    token_overrides_by_variant = {},
    overrides = {},
    overrides_by_variant = {
      fuoco = {
        SnacksPickerListCursorLine = { bg = "ui.cursorline" },
      },
    },
  },
}
