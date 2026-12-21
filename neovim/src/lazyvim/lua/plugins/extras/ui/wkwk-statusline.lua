return {
  { "nvim-lualine/lualine.nvim", enabled = false },
  {
    "wkwk-hehe/Wkwk.Statusline",
    name = "Wkwk.Statusline",
    dev = true,
    config = function()
      require("wkwk.statusline").setup()
    end,
  },
}
