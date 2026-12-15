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

---@param dir string
---@return boolean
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

---@param dir string
---@return boolean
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
  local cur_uri = vim.uri_from_bufnr(bufnr)

  -- Ensure angularls is running and attached to the starting buffer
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
  local vtsls_client, angular_client
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    local ok, supported = pcall(function()
      return client:supports_method("textDocument/rename", bufnr)
    end)
    if ok and supported then
      clients[#clients + 1] = client
      if client.name == "vtsls" then
        vtsls_client = client
      elseif client.name == "angularls" then
        angular_client = client
      end
    end
  end

  if #clients == 0 then
    vim.lsp.buf.rename()
    return
  end

  -- Sort angularls first so its template/component edits win overlap conflicts
  table.sort(clients, function(a, b)
    return a.name == "angularls" and b.name ~= "angularls"
  end)

  local params = vim.lsp.util.make_position_params(0, "utf-16")
  local default_name = vim.fn.expand("<cword>")

  vim.ui.input({ prompt = "New name: ", default = default_name }, function(new_name)
    if not new_name or new_name == "" or new_name == default_name then
      return
    end

    local seen = {}
    local changes = {}
    local accepted = {}
    local raw_vtsls_alias_detected = false
    local temp_buffers = {}
    local applied = false
    local start_tick = vim.api.nvim_buf_get_changedtick(bufnr)

    local function pos_lt(a, b)
      return a.line < b.line or (a.line == b.line and a.character < b.character)
    end
    local function pos_le(a, b)
      return a.line < b.line or (a.line == b.line and a.character <= b.character)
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
      local list = accepted[uri] or {}
      for _, r in ipairs(list) do
        local overlap = pos_lt(range.start, r["end"]) and pos_lt(r.start, range["end"])
        if
          not overlap
          and range.start.line == range["end"].line
          and range.start.character == range["end"].character
        then
          overlap = pos_le(r.start, range.start) and pos_le(range.start, r["end"])
        end
        if overlap then
          return
        end
      end
      seen[key] = true
      accepted[uri] = list
      list[#list + 1] = range
      changes[uri] = changes[uri] or {}
      changes[uri][#changes[uri] + 1] = { range = range, newText = text }
    end

    local function reset_collected()
      seen, accepted, changes = {}, {}, {}
      raw_vtsls_alias_detected = false
    end

    -- Only open hidden buffers for files angularls needs (components/templates).
    -- Set filetype BEFORE bufload so LSP didOpen receives accurate languageId.
    local function attach_angular_hidden(path)
      if not angular_client then
        return
      end
      local existing = vim.fn.bufnr(path)
      local was_loaded = existing > 0 and vim.api.nvim_buf_is_loaded(existing)
      local b = vim.fn.bufadd(path)
      if not was_loaded then
        temp_buffers[b] = true
        vim.bo[b].buflisted = false
        vim.bo[b].bufhidden = "hide"
      end
      if vim.bo[b].filetype == "" then
        local ft = vim.filetype.match({ buf = b, filename = path })
        if ft then
          vim.bo[b].filetype = ft
        end
      end
      if not was_loaded then
        vim.fn.bufload(b)
      end
      if not vim.lsp.buf_is_attached(b, angular_client.id) then
        pcall(vim.lsp.buf_attach_client, b, angular_client.id)
      end
    end

    local function unload_temp_buffers()
      for b in pairs(temp_buffers) do
        if vim.api.nvim_buf_is_valid(b) and vim.api.nvim_buf_is_loaded(b) and b ~= bufnr then
          if vim.bo[b].modified then
            vim.bo[b].buflisted = true
          else
            pcall(vim.api.nvim_buf_delete, b, { unload = true })
          end
        end
      end
      temp_buffers = {}
    end

    -- Cache tsconfig lookups per directory to avoid repeated globbing
    local project_cache = {}
    local function project_key(path)
      local is_spec = path:match("%.spec%.[^.]+$") ~= nil
      local orig_dir = vim.fs.dirname(path)
      local cached = project_cache[orig_dir]
      if cached then
        return cached .. (is_spec and "|spec" or "")
      end
      local dir = orig_dir
      while dir and dir ~= "" and dir ~= "/" do
        if #vim.fn.glob(dir .. "/tsconfig*.json", false, true) > 0 then
          project_cache[orig_dir] = dir
          return dir .. (is_spec and "|spec" or "")
        end
        local parent = vim.fs.dirname(dir)
        if parent == dir then
          break
        end
        dir = parent
      end
      project_cache[orig_dir] = orig_dir
      return path
    end

    local function apply_final()
      if applied then
        return
      end
      applied = true
      if vim.tbl_isempty(changes) then
        vim.notify("[LSP] Rename: no server returned edits", vim.log.levels.WARN)
        unload_temp_buffers()
        return
      end
      if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_get_changedtick(bufnr) ~= start_tick then
        vim.notify("[LSP] Rename aborted: buffer changed while computing", vim.log.levels.WARN)
        unload_temp_buffers()
        return
      end
      vim.lsp.util.apply_workspace_edit({ changes = changes }, "utf-16")
      unload_temp_buffers()
    end

    -- Query all clients concurrently. If vtsls responds first, cap angularls wait at 1200ms
    -- so cold ngserver startup doesn't stall pure-TS renames.
    local function collect_once(rename_params, done)
      local called = false
      local function done_once()
        if not called then
          called = true
          done()
        end
      end

      local hard_timer = vim.defer_fn(done_once, 5000)
      local vtsls_timer = nil
      local pending = #clients
      local alias_pattern = "^" .. vim.pesc(default_name) .. "%s+as%s+" .. vim.pesc(new_name) .. "$"

      local function step_done(client_name)
        pending = pending - 1
        if pending <= 0 then
          if hard_timer then
            pcall(function()
              hard_timer:stop()
            end)
          end
          if vtsls_timer then
            pcall(function()
              vtsls_timer:stop()
            end)
          end
          done_once()
        elseif client_name == "vtsls" and not vtsls_timer then
          vtsls_timer = vim.defer_fn(done_once, 1200)
        end
      end

      for _, client in ipairs(clients) do
        local req_params = vim.tbl_extend("force", vim.deepcopy(rename_params), { newName = new_name })
        local sent = client:request("textDocument/rename", req_params, function(_, result)
          if type(result) == "table" then
            local function process_edit(uri, edit)
              if client.name == "vtsls" and edit.newText and edit.newText:match(alias_pattern) then
                raw_vtsls_alias_detected = true
              end
              add_edit(uri, edit.range, edit.newText)
            end
            if result.changes then
              for uri, edits in pairs(result.changes) do
                for _, edit in ipairs(edits) do
                  process_edit(uri, edit)
                end
              end
            end
            if result.documentChanges then
              for _, dc in ipairs(result.documentChanges) do
                local uri = dc.textDocument and dc.textDocument.uri
                if uri and dc.edits then
                  for _, edit in ipairs(dc.edits) do
                    process_edit(uri, edit)
                  end
                end
              end
            end
          end
          step_done(client.name)
        end, bufnr)
        if not sent then
          step_done(client.name)
        end
      end
    end

    local function definition_location(cb, tries)
      tries = tries or 0
      local pending = #clients
      local fallback
      local called = false
      local function finish()
        if called then
          return
        end
        called = true
        if fallback and fallback.uri ~= cur_uri then
          cb(fallback)
        elseif tries < 3 then
          vim.defer_fn(function()
            definition_location(cb, tries + 1)
          end, 200)
        else
          cb(fallback)
        end
      end

      vim.defer_fn(finish, 2000)
      for _, client in ipairs(clients) do
        local sent = client:request("textDocument/definition", params, function(_, res)
          if type(res) == "table" then
            local loc = res.uri and res or res[1]
            if loc and loc.targetUri then
              loc = { uri = loc.targetUri, range = loc.targetSelectionRange or loc.targetRange }
            end
            if loc and loc.uri and loc.range then
              if loc.uri ~= cur_uri then
                fallback = loc
              else
                fallback = fallback or loc
              end
            end
          end
          pending = pending - 1
          if pending <= 0 then
            finish()
          end
        end, bufnr)
        if not sent then
          pending = pending - 1
          if pending <= 0 then
            finish()
          end
        end
      end
    end

    local function expand_and_finish(rename_params, opts)
      opts = opts or {}
      local function settle()
        if opts.fallback and vim.tbl_isempty(changes) then
          seen, accepted, changes = opts.fallback.seen, opts.fallback.accepted, opts.fallback.changes
        end
        apply_final()
      end

      local can_slow = default_name:match("^[%a_][%w_]*$") ~= nil and vim.fn.exepath("rg") ~= ""
      if not can_slow or (not opts.force and vim.tbl_count(changes) > 1) then
        if opts.fallback and vim.tbl_isempty(changes) then
          collect_once(rename_params, settle)
        else
          settle()
        end
        return
      end

      local root = (vtsls_client and vtsls_client.root_dir)
        or (angular_client and angular_client.root_dir)
        or vim.fs.root(bufnr, { "nx.json", "angular.json", ".git" })
        or vim.uv.cwd()
      local cur_name = vim.api.nvim_buf_get_name(bufnr)

      -- Non-blocking ripgrep scan across workspace
      vim.system({
        "rg",
        "-l",
        "-w",
        "--no-messages",
        "-g",
        "!node_modules/**",
        "-g",
        "!dist/**",
        "-g",
        "!.nx/**",
        "-g",
        "!tmp/**",
        "-g",
        "*.{ts,tsx,mts,cts,js,jsx,mjs,cjs,html}",
        default_name,
        root,
      }, { text = true }, function(obj)
        vim.schedule(function()
          local lines = vim.split(obj.stdout or "", "\n", { trimempty = true })
          local seen_projects = {}
          local ts_reps = {}
          local ng_files = {}

          for _, path in ipairs(lines) do
            if path ~= cur_name then
              if path:match("%.html$") then
                ng_files[path] = true
                -- Ensure sibling component TS is loaded so ngserver builds its TCB
                local sibling_ts = path:gsub("%.html$", ".ts")
                if vim.uv.fs_stat(sibling_ts) then
                  ng_files[sibling_ts] = true
                end
              elseif path:match("%.component%.ts$") then
                ng_files[path] = true
              end

              local key = project_key(path)
              if not seen_projects[key] then
                seen_projects[key] = true
                ts_reps[#ts_reps + 1] = path
                if #ts_reps >= 35 then
                  break
                end
              end
            end
          end

          -- Attach angularls only to matched Angular component/template files
          for path in pairs(ng_files) do
            attach_angular_hidden(path)
          end

          if not vtsls_client or #ts_reps == 0 then
            collect_once(rename_params, settle)
            return
          end

          -- Warm tsserver projects directly via projectInfo without opening buffers
          local pending = #ts_reps
          local ready = false
          local function on_projects_ready()
            if ready then
              return
            end
            ready = true
            -- Single deterministic pass once all tsserver projects report ready
            collect_once(rename_params, settle)
          end

          vim.defer_fn(on_projects_ready, 3500)
          for _, path in ipairs(ts_reps) do
            local sent = vtsls_client:request("workspace/executeCommand", {
              command = "typescript.tsserverRequest",
              arguments = { "projectInfo", { file = path, needFileNameList = false } },
            }, function()
              pending = pending - 1
              if pending <= 0 then
                on_projects_ready()
              end
            end, bufnr)
            if not sent then
              pending = pending - 1
              if pending <= 0 then
                on_projects_ready()
              end
            end
          end
        end)
      end)
    end

    -- Step 1: Initial rename pass at cursor
    collect_once(params, function()
      if not raw_vtsls_alias_detected then
        expand_and_finish(params)
        return
      end

      -- Step 2: Cursor was on an imported symbol usage (vtsls produced an alias edit).
      -- Re-anchor at the true declaration so all consumers update globally without aliasing.
      definition_location(function(loc)
        if not loc then
          expand_and_finish(params)
          return
        end
        local def_path = vim.uri_to_fname(loc.uri)
        local def_params = {
          textDocument = { uri = loc.uri },
          position = { line = loc.range.start.line, character = loc.range.start.character },
        }
        if loc.uri:match("^file:") and vim.uv.fs_stat(def_path) then
          attach_angular_hidden(def_path)
        end
        local first = { seen = seen, accepted = accepted, changes = changes }
        reset_collected()
        expand_and_finish(def_params, { force = true, fallback = first })
      end)
    end)
  end)
end

M.dir_is_angular = dir_is_angular
M.is_angular_dir = is_angular_dir

-- Configure tsserver plugin, and register the merged rename on vtsls
-- too: server keys only activate once that server attaches to a
-- buffer, so without this the key is dead in a TS buffer opened
-- before angularls ever started.
M.vtsls_options = function(_, opts)
  -- vtsls only exists when the typescript.vtsls extra is the active
  -- TS server; LazyVim.extend would error on a nil server entry.
  if opts.servers and opts.servers.vtsls then
    LazyVim.extend(opts.servers.vtsls, "settings.vtsls.tsserver.globalPlugins", {
      {
        name = "@angular/language-server",
        location = LazyVim.get_pkg_path("angular-language-server", "/node_modules/@angular/language-server"),
        enableForWorkspaceTypeScriptVersions = false,
      },
    })
    opts.servers.vtsls.keys = opts.servers.vtsls.keys or {}
    table.insert(opts.servers.vtsls.keys, {
      "<leader>cr",
      -- rename_symbol,
      function()
        M.rename_symbol()
      end,
      desc = "Rename variable",
    })
    -- No `useAliasesForRenames = false` here: it would also make
    -- shorthand properties change object keys (`{ name }` ->
    -- `{ newName }`). The handler detects the alias form and
    -- re-anchors the rename at the declaration instead.
    -- Root vtsls at the workspace root in Angular/Nx projects.
    -- Default root resolution picks the nearest tsconfig/package,
    -- so a util opened from its lib folder gets a tsserver whose
    -- program is only that lib — renames then miss every reference
    -- in the apps that import it. The workspace-root tsconfig
    -- program spans all projects, like angularls already does.
    -- Non-Angular projects keep the usual marker fallback.
    opts.servers.vtsls.root_dir = function(bufnr, on_dir)
      local root = vim.fs.root(bufnr, { "angular.json", "nx.json" })
        or vim.fs.root(bufnr, { "tsconfig.base.json", "tsconfig.json", "package.json", "jsconfig.json", ".git" })
      if root then
        on_dir(root)
      end
    end
  end
end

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
