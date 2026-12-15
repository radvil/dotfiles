local popups = {
  "TelescopeResults",
  "TelescopePrompt",
  "neo-tree-popup",
  "DressingInput",
  "flash_prompt",
  "cmp_menu",
  "WhichKey",
  "lspinfo",
  "incline",
  "notify",
  "prompt",
  "mason",
  "noice",
  "lazy",
  "oil",
}

local sidebars = {
  "neo-tree",
  "NvimTree",
  "Outline",
}

local pick_ignores = {}
for _, value in ipairs(vim.list_extend(vim.deepcopy(popups), sidebars)) do
  pick_ignores[value] = true
end

return {
  "s1n7ax/nvim-window-picker",
  opts = {
    show_prompt = false,
    hint = "floating-big-letter",
    prompt_message = "Window » Pick",
    filter_rules = {
      autoselect_one = true,
      include_current = false,
      bo = {
        buftype = { "terminal" },
        filetype = popups,
      },
    },
  },

  keys = {
    {
      "<leader>ww",
      function()
        local win = require("window-picker").pick_window({ include_current_win = false })
        if not win then
          return
        end
        vim.api.nvim_set_current_win(win)
      end,
      desc = "Pick/select window",
    },
    {
      "<leader>ws",
      function()
        -- abort if current buffer ft is blacklisted
        if pick_ignores[vim.bo.filetype] then
          ---@diagnostic disable-next-line: missing-fields
          LazyVim.warn("Can't swap current window!", { title = "Window picker" })
          return
        end
        local picked_win = require("window-picker").pick_window({
          include_current_win = false,
          filter_rules = {
            bo = {
              filetype = vim.tbl_keys(vim.deepcopy(pick_ignores)),
            },
          },
        })
        if not picked_win then
          return
        end
        local source_buf = vim.api.nvim_get_current_buf()
        local picked_buf = vim.api.nvim_win_get_buf(picked_win)
        vim.api.nvim_win_set_buf(picked_win, source_buf)
        vim.schedule(function()
          vim.api.nvim_win_set_buf(vim.api.nvim_get_current_win(), picked_buf)
          -- cursor follow new buf's win
          vim.api.nvim_set_current_win(picked_win)
        end)
      end,
      desc = "Pick/select window to swap",
    },
    {
      "<leader>wx",
      function()
        local picked = require("window-picker").pick_window({
          include_current_win = true,
          filter_rules = {
            bo = {
              filetype = popups,
            },
          },
        })
        if not picked then
          return
        end
        -- TODO: fix treesitter context window!
        -- local bufnr = A.nvim_win_get_buf(picked)
        -- vim.print(vim.bo[bufnr].buftype)
        vim.api.nvim_win_close(picked, false)
      end,
      desc = "Pick/select window to close",
    },
  },
}
