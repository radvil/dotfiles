return {
  "which-key.nvim",
  opts = {
    preset = "helix",
    show_help = true,
    notify = false,
    plugins = {
      marks = true,
      registers = true,
      spelling = {
        enabled = true,
        suggestions = 20,
      },
    },
    icons = {
      breadcrumb = "»",
      separator = "➜",
      group = "+ ",
    },
    disable = {
      bt = { "terminal" },
      ft = {
        "DiffviewFiles",
        "NeogitStatus",
        "Dashboard",
        "dashboard",
        "MundoDiff",
        "NvimTree",
        "neo-tree",
        "Outline",
        "prompt",
        "Mundo",
        "alpha",
        "help",
        "dbui",
        "edgy",
        "dirbuf",
        "fugitive",
        "fugitiveblame",
        "gitcommit",
        "Trouble",
        "alpha",
        "help",
        "qf",
      },
    },
    trigger = {
      {
        { "[", mode = "nxsot" },
        { "]", mode = "nxsot" },
        { "z", mode = "nxsot" },
        { "`", mode = "nxsot" },
      },
    },
    layout = {
      align = "left",
      spacing = 5,
      height = {
        min = 3,
        max = 9,
      },
    },
  },
}
