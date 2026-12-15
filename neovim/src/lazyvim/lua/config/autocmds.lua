---@diagnostic disable: assign-type-mismatch
-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here

vim.api.nvim_create_user_command("BAD", function()
  local current_bufnr = vim.api.nvim_get_current_buf()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[bufnr].buftype == "" and bufnr ~= current_bufnr then
      Snacks.bufdelete(bufnr)
    end
  end
  vim.schedule(function()
    vim.cmd("tabonly")
    vim.cmd("only")
    vim.cmd("ls")
  end)
end, { desc = "Delete all buffers" })

-- TODO: Remove autocommand later since I barely use them
vim.api.nvim_create_user_command(
  "NeoDotfiles",
  LazyVim.pick("auto", { cwd = os.getenv("DOTFILES") }),
  { desc = "Searh Dotfiles" }
)

vim.api.nvim_create_user_command(
  "NeoNotes",
  LazyVim.pick("find_files", {
    prompt_title = "🧾[N]otes/Obsidian",
    sorting_strategy = "descending",
    cwd = os.getenv("NOTES_DIR"),
    -- no_ignore = false,
    hidden = false,
  }),
  { desc = "Search Notes" }
)

-- stylua: ignore start
vim.keymap.set("n", "<leader>/N", "<cmd>NeoNotes<cr>", { desc = "[N]otes" })
vim.keymap.set("n", "<leader>/D", "<cmd>NeoDotfiles<cr>", { desc = "[D]otfiles" })

-- stylua: ignore end

local cursor_pos = nil
local skip_next_mode_change = false
vim.api.nvim_create_autocmd("ModeChanged", {
  pattern = { "v:n", "V:n", "\22:n" },
  callback = function()
    if skip_next_mode_change then
      skip_next_mode_change = false
      return
    end
    if cursor_pos then
      vim.api.nvim_win_set_cursor(0, cursor_pos)
      cursor_pos = nil
    end
  end,
})
vim.keymap.set({ "n", "v" }, "<leader>a", function()
  if not require("utils").isValidBuffer() then
return
end
  local mode = vim.fn.mode(1)
  cursor_pos = vim.api.nvim_win_get_cursor(0)
  -- ignore the initial visual-to-normal transition
  if mode == "v" or mode == "V" or mode == "\22" then
    skip_next_mode_change = true
  end
  vim.api.nvim_input("<Esc>ggVG")
end, { desc = "Select all" })
