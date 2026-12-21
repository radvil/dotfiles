local quit_cmd = function()
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-c>", true, false, true), "n", false)
end

return {
  "saghen/blink.cmp",
  opts = {
    appearance = {
      kind_icons = LazyVim.config.icons.kinds,
    },
    completion = {
      documentation = {
        auto_show = false,
        auto_show_delay_ms = 500,
      },
      accept = {
        auto_brackets = {
          enabled = false,
        },
      },
      list = {
        selection = {
          preselect = false,
          auto_insert = true,
        },
      },
      ghost_text = { enabled = false },
      menu = {
        auto_show = true,
        -- draw = {
        -- columns = {
        --   { "label", "label_description", gap = 1 },
        --   { "kind_icon", "kind" },
        -- },
        -- },
      },
    },
    keymap = {
      -- preset = "enter",
      -- ["<cr>"] = false,
      ["<c-y>"] = { "accept", "fallback" },
      -- ["<c-y>"] = { "select_and_accept" },
      ["<a-space>"] = { "hide", "fallback" },
      ["<c-k>"] = { "show_documentation", "hide_documentation", "fallback" },
    },
    -- fallback, fallback_to_mappings, show, show_and_insert, show_and_insert_or_accept_single,
    -- hide, cancel, accept, accept_and_enter, select_and_accept, select_accept_and_enter, select_prev, select_next, insert_prev, insert_next,
    -- show_documentation, hide_documentation, scroll_documentation_up, scroll_documentation_down,
    -- show_signature, hide_signature, scroll_signature_up, scroll_signature_down, snippet_forward, snippet_backward or false to disable;
    cmdline = {
      keymap = {
        ["<Tab>"] = { "show", "select_and_accept" },
        ["<c-space>"] = { "show", "hide" },
        ["<a-bs>"] = { "cancel", "fallback" },
        ["<a-q>"] = { "cancel" },
        ["<a-space>"] = { quit_cmd },
      },
    },
    sources = {
      providers = {
        cmdline = {
          min_keyword_length = function(ctx)
            if ctx.mode == "cmdline" and string.find(ctx.line, " ") == nil then
              return 3
            end
            return 0
          end,
        },
      },
    },
  },
}
