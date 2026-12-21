---@diagnostic disable: assign-type-mismatch
-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
local Utils = require("utils")
local map = vim.keymap.set

---- either both of these affect window navigation
-- map({ "n", "x", "v" }, "<nL>", "<nop>")
-- map("n", "<a-q>", "<nop>")
map({ "n", "x", "v" }, "q", "<nop>")

map("", "<c-z>", ":undo<cr>", { nowait = true })
map("n", "Q", "q", { nowait = true, desc = "toggle recording" })
map({ "n", "i", "x", "v", "s", "o", "c", "t" }, "<a-q>", "<esc>", { desc = "[esc]" })

--map({ "n", "i", "s", "o" }, "<a-space>", "<esc>", { desc = "[esc] with space" })
map({ "n", "i", "x", "v", "s", "o", "c", "t" }, "<a-space>", "<esc>", { desc = "[esc] with space" })

-- base
map("v", "<", "<gv", { desc = "indent left" })
map("v", ">", ">gv", { desc = "indent right" })
map("n", "U", "<c-r>", { nowait = true, desc = "redo" })
map("n", "ZZ", ":conf qa<cr>", { nowait = true, desc = "quit all +confirmation" })
-- NOTE: Try use builtint `[<space> or ]<space> isntead
-- map("n", "<a-cr>", "o<esc>", { desc = "add one line down" })
map("i", "<c-h>", "<left>", { desc = "Shift one char left" })
map("i", "<c-l>", "<right>", { desc = "Shift one char right" })
map({ "i", "c" }, "<M-BS>", "<c-w>", { desc = "Delete backward" })
map({ "i", "c" }, "<a-i>", "<space><left>", { desc = "Tab backward" })
map({ "i", "n", "s" }, "<esc>", function()
  vim.cmd("noh")
  LazyVim.cmp.actions.snippet_stop()
  return "<esc>"
end, { expr = true, desc = "Escape and Clear hlsearch" })

-- see: autocmd for select all
-- map({ "n", "x", "v" }, "ga", "<esc>ggVG", { nowait = true, desc = "select all" })
map({ "n", "x", "o" }, "n", "'Nn'[v:searchforward].'zv'", { expr = true, desc = "next search result" })
map({ "n", "x", "o" }, "N", "'nN'[v:searchforward].'zv'", { expr = true, desc = "prev search result" })

-- stylua: ignore start

-- formatting
map({ "n", "v" }, "<leader>cf", function() LazyVim.format({ force = true }) end, { desc = "code [f]ormat" })
LazyVim.format.snacks_toggle():map("<leader>uf")
LazyVim.format.snacks_toggle(true):map("<leader>uF")

-- diagnostic
local diagnostic_goto = function(next, severity)
  return function()
    vim.diagnostic.jump({
      count = (next and 1 or -1) * vim.v.count1,
      severity = severity and vim.diagnostic.severity[severity] or nil,
      float = true,
    })
  end
end

map("n", "<leader>cd", vim.diagnostic.open_float, { desc = "code line [d]iagnostics" })
map({ "n", "v", "x" }, "]d", diagnostic_goto(true), { desc = "go to next [d]iagnostic" })
map({ "n", "v", "x" }, "[d", diagnostic_goto(false), { desc = "go to prev [d]iagnostic" })
map({ "n", "v", "x" }, "]x", diagnostic_goto(true, "ERROR"), { desc = "go to next [e]rror" })
map({ "n", "v", "x" }, "[x", diagnostic_goto(false, "ERROR"), { desc = "go to prev [e]rror" })
map({ "n", "v", "x" }, "]w", diagnostic_goto(true, "WARN"), { desc = "go to next [w]arning" })
map({ "n", "v", "x" }, "[w", diagnostic_goto(false, "WARN"), { desc = "go to prev [w]arning" })

-- clipboard
if vim.opt.clipboard ~= "unnamedplus" then
  -- map(mode, "<Leader>y", '"+y',  { desc = "[y]ank to system clipboard" })
  -- map(mode, "<Leader>p", '"+p',  { desc = "[p]aste after from system clipboard" })
  map({ "n", "v" }, "<Leader>x", '"_d',  { desc = "[x]elete without yanking" })
  map("n",          "<Leader>X", '"_D',  { desc = "[X]elete line without yanking" })
  map("n",          "x",         '"_x',  { noremap = true, silent = true })

  map({ "o", "x" },           "p", '"_dP', { desc = "[p]aste from system clipboard (system)", nowait = true })
  map("n",                    "gP",        '"+P',  { desc = "[P]aste before cursor (system)", nowait = true })
  map({ "n", "o", "x", "v" }, "<Leader>P", '"+P',  { desc = "[P]aste before from system clipboard", nowait = true })
  map({ "n", "v" },           "<leader>p", '"+p',  { desc = "[p]aste from system clipboard (system)", nowait = true })

  map({ "n", "o", "x", "v" }, "<Leader>d", '"+d',  { desc = "[d]elete (cut) to system clipboard", nowait = true })
  map({ "n", "o", "x", "v" }, "<Leader>D", '"+D',  { desc = "[D]elete line (cut) to system clipboard", nowait = true })

  map("n",                    "gY",        '"+y$', { desc = "[Y]ank to end of line (system)", nowait = true })
  map("n",                    "<Leader>Y", '"+Y',  { desc = "[Y]ank line to system clipboard", nowait = true })
  map({ "n", "o", "x", "v" }, "<leader>y", '"+y',  { desc = "[y]ank to system clipboard (system)", nowait = true })
end

-- Clear search, diff update and redraw
map( "n", "<leader>ur", "<cmd>nohlsearch<bar>diffupdate<bar>normal! <c-l><cr>", { desc = "redraw / update ui" })

-- swap lines
map("n", "[e", ":m .-2<cr>==", { desc = "swap current line up" })
map("n", "]e", ":m .+1<cr>==", { desc = "swap current line down" })
map("i", "[e", "<esc>:m .-2<cr>==gi", { desc = "swap current line up" })
map("i", "]e", "<esc>:m .+1<cr>==gi", { desc = "swap current line down" })
map("v", "[e", ":m '<-2<cr>gv=gv", { desc = "swap selected lines up" })
map("v", "]e", ":m '>+1<cr>gv=gv", { desc = "swap selected lines down" })

-- windows
if not LazyVim.has("nvim-window-picker") then
  map("n", "<leader>ww", "<c-w>p", { desc = "last used window" })
end
map("n", "<leader>wd", "<c-w>c", { desc = "delete current window" })
if not LazyVim.has("smart-splits.nvim") then
  map("n", "<c-h>", "<c-w>h", { remap = true, desc = "go to left window" })
  map("n", "<c-j>", "<c-w>j", { remap = true, desc = "go to lower window" })
  map("n", "<c-k>", "<c-w>k", { remap = true, desc = "go to upper window" })
  map("n", "<c-l>", "<c-w>l", { remap = true, desc = "go to right window" })
  map("n", "<c-up>", ":resize +2<cr>", { desc = "window height+1" })
  map("n", "<c-down>", ":resize -2<cr>", { desc = "window height-1" })
  map("n", "<c-left>", ":vertical resize -2<cr>", { desc = "window width-1" })
  map("n", "<c-right>", ":vertical resize +2<cr>", { desc = "window width+1" })
end

---buffers
map("n", "<leader>`", "<cmd>e #<cr>", { desc = "go to recent buffer" })
map("n", "<leader>bb", "<cmd>e #<cr>", { desc = "go to recent [b]uffer" })
map("n", "[b", ":bprevious<cr>", { desc = "prev[ous buffer" })
map("n", "]b", ":bnext<cr>", { desc = "n]xt buffer" })

map("n", "<leader>bd", function () Snacks.bufdelete() end, { desc = "[d]elete buffer" })
map("n", "<c-w>q", "<cmd>:bd<cr>", { desc = "[q]uit window+buffer" })
if not LazyVim.has("bufferline.nvim") then
  map("n", "<a-[>", ":bprevious<cr>", { desc = "prev[ous buffer" })
  map("n", "<a-]>", ":bnext<cr>", { desc = "n]xt buffer" })
end

-- quickfix
map("n", "[q", vim.cmd.cprev, { desc = "Previous Quickfix" })
map("n", "]q", vim.cmd.cnext, { desc = "Next Quickfix" })

-- toggle options
Snacks.toggle.option("spell", { name = "Spelling"}):map("<leader>us")
Snacks.toggle.option("wrap", {name = "Wrap"}):map("<leader>uw")
Snacks.toggle.option("relativenumber", { name = "Relative Number"}):map("<leader>uL")
Snacks.toggle.option("conceallevel", {off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2}):map("<leader>uc")
Snacks.toggle.option("background", { off = "light", on = "dark" , name = "Dark Background"}):map("<leader>ub")
Snacks.toggle.option("showtabline", { off = 0, on = vim.o.showtabline > 0 and vim.o.showtabline or 2, name = "Tabline" }):map("<leader>uA")
Snacks.toggle.treesitter():map("<leader>ut")
Snacks.toggle.indent():map("<leader>ui")
Snacks.toggle.scroll():map("<leader>uS")
Snacks.toggle.diagnostics():map("<leader>ud")
Snacks.toggle.line_number():map("<leader>ul")
Snacks.toggle.animate():map("<leader>ua")

if vim.lsp.inlay_hint then
  Snacks.toggle.inlay_hints():map("<leader>uh")
end

-- lazygit
if Utils.command_exists("lazygit") then
  map("n", "<leader>gg", function() Snacks.lazygit( { cwd = LazyVim.root.git() }) end, { desc = "Lazygit (Root Dir)" })
  map("n", "<leader>gG", function() Snacks.lazygit() end, { desc = "Lazygit (cwd)" })
  map("n", "<leader>gb", function() Snacks.git.blame_line() end, { desc = "Git Blame Line" })
  map("n", "<leader>gB", function() Snacks.gitbrowse() end, { desc = "Git Browse" })
  map("n", "<leader>gf", function() Snacks.lazygit.log_file() end, { desc = "Lazygit Current File History" })
  map("n", "<leader>gl", function() Snacks.lazygit.log({ cwd = LazyVim.root.git() }) end, { desc = "Lazygit Log" })
  map("n", "<leader>gL", function() Snacks.lazygit.log() end, { desc = "Lazygit Log (cwd)" })
end

-- floating terminal
local ft = function(cmd, root)
  local label = (type(cmd) == "table" and cmd[1] or cmd) or "Terminal"
  Snacks.terminal.toggle(cmd, {
    cwd = root and LazyVim.root() or vim.uv.cwd(),
    win = {
      title = "  " .. label,
      title_pos = "right",
      -- height= 0.4,
      -- width = 0.8,
    }
  })
end
map({ "n", "t" }, [[<c-\>]], function() ft(nil) end, { desc = [[toggle term[\]nal (cwd)]] })
map("n", "<leader>tN", function() ft(nil) end, { desc = "[N]ew terminal (cwd)" })
map("n", "<leader>tn", function() ft(nil, true) end, { desc = "[n]ew terminal (root)" })
map("n", "<leader>tH", function()
  if Utils.command_exists("btop") then ft("btop")
  else ft("htop") end
end, { desc = "run [H/B]top" })
map("n", "<leader>tP", function() ft({ "ping", "9.9.9.9" }) end, { desc = "run [P]ing test" })
map("n", "<leader>tj", function()
  Snacks.terminal("zmux", {
    auto_close = true,
    win = {
      title = "  zmux",
      border = "solid",
      width= 0.6,
      height= 0.3
    }
  })
end, { desc = "run zmux" })

map("n", "<leader>tc", function()
  Snacks.terminal("cpx", {
    auto_close = true,
    start_insert = true,
    win = {
      title = "  Copy from clipboard",
      border = "double",
      width= 0.5,
      height= 0.3
    }
  })
end, { desc = "Clipboad history" })

map("n", "<leader>fe", function()
  Snacks.terminal.toggle("spf", {
    -- cwd = vim.uv.os_homedir(),
    cwd = vim.uv.cwd(),
    win = {
      title = "   Super File Manager",
      title_pos = "right",
    }
  })
end, { desc = "Open Super File Manager" })

-- experimental keymap
map({ "n", "x", "v", "o" }, "H", "^", { desc = "start of line (non blank)" })
map({ "n", "x", "v", "o" }, "L", "$", { desc = "end of the line" })
map({ "n", "x", "v" }, "s", "<nop>", { remap = true, desc = "[reset]" })
map({ "i", "n" }, "<c-s>", "<cmd>write<cr><esc>", { desc = "save changes" })
map("n", "Zt", ":tabclose<cr>", { desc = "quit [t]ab" })
map("n", "Zb", "<cmd>BD<cr>", { desc = "quit [b]uffer" })
map("n", "ZB", "<cmd>BAD<cr>", { desc = "quit [B]uffers" })
map("n", "Zw", "<c-w>c", { desc = "quit [w]indow" })
map("n", "Zf", ":fclose<cr>", { desc = "quit [f]loating window" })
map("n", "<leader>K", "<cmd>norm! K<cr>", { desc = "Keywordprg" })

-- Toggle transparency
-- map("n", "<leader>uT", function()
--   LazyVim.try(Utils.reload_theme(function() vim.g.neo_transparent = not vim.g.neo_transparent end))
-- end, { desc = "Toggle transparent background" })

-- Toggle dim
map("n", "<leader>uD", function()
  LazyVim.try(Utils.reload_theme(function () vim.g.neo_diminactive = not vim.g.neo_diminactive end))
end, { desc = "Toggle dim background" })

-- stylua: ignore end

local function preview_markdown()
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" then
    vim.notify("Buffer has no file name", vim.log.levels.ERROR)
    return
  end
  if vim.bo[buf].modified then
    vim.cmd.write()
  end
  Snacks.terminal.open({ "glow", file, "--tui" }, {
    interactive = true,
    auto_close = true,
    win = {
      width = 0.5,
      position = "right",
      border = "single",
      style = "terminal",
    },
  })
end
vim.keymap.set("n", "<leader>mp", preview_markdown, {
  desc = "Markdown: Preview via TUI",
})
