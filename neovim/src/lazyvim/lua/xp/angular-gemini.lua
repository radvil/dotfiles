local M = {}

M.__loaded = false

-- Cache keyed by the *input* directory and consulted before any filesystem
-- walk, so repeated calls are O(1). Both positive and negative results are
-- cached (including every ancestor visited during the walk), and the whole
-- cache is dropped whenever a marker file is written/created/deleted.
---@type table<string, boolean>
local workspace_cache = {}

---@param path string
---@return boolean
local function path_exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

---Stream-scan a file line by line (no whole-file concat) for any needle.
---@param path string
---@param needles string[]
---@return boolean
local function file_contains(path, needles)
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok or type(lines) ~= "table" then
    return false
  end
  for _, line in ipairs(lines) do
    for _, needle in ipairs(needles) do
      if line:find(needle, 1, true) then
        return true
      end
    end
  end
  return false
end

local function dir_is_angular(dir)
  if path_exists(vim.fs.joinpath(dir, "angular.json")) then
    return true
  end
  -- An Nx project.json only counts when it actually targets Angular;
  -- not every Nx project is an Angular project.
  local project_json = vim.fs.joinpath(dir, "project.json")
  if path_exists(project_json) and file_contains(project_json, { '"@angular', '"@nx/angular' }) then
    return true
  end
  -- package.json may live at any ancestor (Nx hoists deps to the root),
  -- so a miss here does not stop the upward walk.
  local pkg_json = vim.fs.joinpath(dir, "package.json")
  return path_exists(pkg_json) and file_contains(pkg_json, { '"@angular/core"' })
end

local function is_angular_dir(dir)
  if dir == "" then
    return false
  end
  local cached = workspace_cache[dir]
  if cached ~= nil then
    return cached
  end
  -- Single upward pass, stopping at the repo boundary. Every directory
  -- visited shares the result, so fill the cache for the whole chain:
  -- a later lookup for any of them (or a subdir hitting one) is O(1).
  local chain = {}
  local result = false
  local current = dir
  while true do
    local hit = workspace_cache[current]
    if hit ~= nil then
      result = hit
      break
    end
    table.insert(chain, current)
    if dir_is_angular(current) then
      result = true
      break
    end
    if path_exists(vim.fs.joinpath(current, ".git")) then
      break
    end
    local parent = vim.fs.dirname(current)
    if parent == current or parent == "" then
      break
    end
    current = parent
  end
  for _, d in ipairs(chain) do
    workspace_cache[d] = result
  end
  return result
end

---@param bufnr integer
---@return boolean
local function is_angular_workspace(bufnr)
  local buf_name = vim.api.nvim_buf_get_name(bufnr)
  local dir = buf_name ~= "" and vim.fs.dirname(buf_name) or (vim.uv.cwd() or "")
  return is_angular_dir(dir)
end

function M.rename_symbol()
  local bufnr = vim.api.nvim_get_current_buf()

  if is_angular_workspace(bufnr) then
    local angular_clients = vim.lsp.get_clients({ name = "angularls" })
    if #angular_clients == 0 then
      local cfg = vim.lsp.config and vim.lsp.config.angularls
      if cfg then
        pcall(vim.lsp.start, cfg, { bufnr = bufnr })
      end
    else
      for _, client in ipairs(angular_clients) do
        if client.id and not vim.lsp.buf_is_attached(bufnr, client.id) then
          pcall(vim.lsp.buf_attach_client, bufnr, client.id)
        end
      end
    end
  end

  local clients = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    local ok, supported = pcall(function()
      return client:supports_method("textDocument/rename", bufnr)
    end)
    if ok and supported then
      clients[#clients + 1] = client
    end
  end

  if #clients == 0 then
    vim.lsp.buf.rename()
    return
  end

  -- Prefer angularls first so template/directive edits win overlap conflicts
  table.sort(clients, function(a, b)
    return a.name == "angularls" and b.name ~= "angularls"
  end)

  local params = vim.lsp.util.make_position_params(0, "utf-16")
  local default_name = vim.fn.expand("<cword>")
  local start_tick = vim.api.nvim_buf_get_changedtick(bufnr)

  vim.ui.input({ prompt = "New name: ", default = default_name }, function(new_name)
    if not new_name or new_name == "" or new_name == default_name then
      return
    end

    local seen = {}
    local accepted = {}
    local changes = {}
    local applied = false

    local function pos_lt(a, b)
      return a.line < b.line or (a.line == b.line and a.character < b.character)
    end
    local function pos_le(a, b)
      return a.line < b.line or (a.line == b.line and a.character <= b.character)
    end

    local function overlaps(r1, r2)
      if pos_lt(r1.start, r2["end"]) and pos_lt(r2.start, r1["end"]) then
        return true
      end
      if
        r1.start.line == r1["end"].line
        and r1.start.character == r1["end"].character
        and pos_le(r2.start, r1.start)
        and pos_le(r1.start, r2["end"])
      then
        return true
      end
      if
        r2.start.line == r2["end"].line
        and r2.start.character == r2["end"].character
        and pos_le(r1.start, r2.start)
        and pos_le(r2.start, r1["end"])
      then
        return true
      end
      return false
    end

    local function add_edit(uri, range, text)
      local key = string.format(
        "%s|%d:%d-%d:%d|%s",
        uri,
        range.start.line,
        range.start.character,
        range["end"].line,
        range["end"].character,
        text
      )
      if seen[key] then
        return
      end
      local list = accepted[uri]
      if not list then
        list = {}
        accepted[uri] = list
      end
      for _, r in ipairs(list) do
        if overlaps(range, r) then
          return
        end
      end
      seen[key] = true
      list[#list + 1] = range
      changes[uri] = changes[uri] or {}
      changes[uri][#changes[uri] + 1] = { range = range, newText = text }
    end

    local function finish()
      if applied then
        return
      end
      applied = true

      if vim.tbl_isempty(changes) then
        vim.notify("[LSP] Rename: no server returned edits", vim.log.levels.WARN)
        return
      end
      if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_get_changedtick(bufnr) ~= start_tick then
        vim.notify("[LSP] Rename aborted: buffer modified during rename", vim.log.levels.WARN)
        return
      end

      vim.lsp.util.apply_workspace_edit({ changes = changes }, "utf-16")
    end

    local done = false
    local function finish_once()
      if not done then
        done = true
        finish()
      end
    end

    -- Cap total wait so a slow/cold client cannot stall fast edits
    local hard_timer = vim.defer_fn(finish_once, 2500)
    local pending = #clients

    local function step()
      pending = pending - 1
      if pending <= 0 then
        if hard_timer then
          pcall(function()
            hard_timer:stop()
          end)
        end
        finish_once()
      end
    end

    for _, client in ipairs(clients) do
      local req_params = vim.tbl_extend("force", vim.deepcopy(params), { newName = new_name })
      local sent = client:request("textDocument/rename", req_params, function(_, result)
        if type(result) == "table" then
          if result.changes then
            for uri, edits in pairs(result.changes) do
              for _, edit in ipairs(edits) do
                add_edit(uri, edit.range, edit.newText)
              end
            end
          end
          if result.documentChanges then
            for _, dc in ipairs(result.documentChanges) do
              local uri = dc.textDocument and dc.textDocument.uri
              if uri and dc.edits then
                for _, edit in ipairs(dc.edits) do
                  add_edit(uri, edit.range, edit.newText)
                end
              end
            end
          end
        end
        step()
      end, bufnr)

      if not sent then
        step()
      end
    end
  end)
end

M.dir_is_angular = dir_is_angular
M.dir_is_angular = is_angular_dir

M.setup = function()
  if M.__loaded then
    return
  end
  M.__loaded = true
  -- Marker files changing on disk invalidates every cached verdict.
  vim.api.nvim_create_autocmd({ "BufWritePost", "BufNewFile", "BufDelete" }, {
    pattern = { "angular.json", "nx.json", "project.json", "package.json" },
    group = vim.api.nvim_create_augroup("AngularWorkspaceCache", { clear = true }),
    callback = function()
      workspace_cache = {}
    end,
  })
  -- Angular templates are *.html on disk, but only `htmlangular` in an
  -- Angular workspace. Set the filetype during detection instead of calling
  -- vim.treesitter.start() from BufReadPost/BufNewFile: that raced LazyVim's
  -- FileType autocmd, which then started the plain `html` parser over the
  -- `angular` one (hence html on newly created files until reopened /
  -- `:set ft=htmlangular`). With the right ft, nvim-treesitter's
  -- htmlangular -> angular registration lets LazyVim start the parser
  -- itself, and conform/angularls (keyed on `htmlangular`) work too.
  -- Detection receives the path, so it also fires for files that do not
  -- exist yet; returning nil falls through to the builtin detection
  -- (including its content-based htmlangular/xhtml heuristics). A pattern,
  -- not an `extension` entry: a nil return from the latter is terminal and
  -- would leave non-Angular *.html buffers with no filetype at all.
  -- Registered at spec-eval time (not in treesitter `opts`, which only runs
  -- when that plugin lazy-loads on LazyFile/VeryLazy) so it is in place
  -- before the first buffer's filetype is detected.
  vim.filetype.add({
    pattern = {
      [".*%.html"] = function(path)
        if is_angular_dir(vim.fs.dirname(path)) then
          return "htmlangular"
        end
      end,
    },
  })
end

M.setup()

return M
