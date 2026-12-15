local M = {}

M.__loaded = false

-- Improved merged rename: single deterministic merge of angularls (template
-- authority) and vtsls/tsserver (TS authority), VS Code-style prepareRename,
-- parallel ripgrep coverage check, monorepo expansion by actually loading
-- matched files into the servers, and synthesized edits for the ngserver
-- private-member template blind spot. Timeouts abort; nothing partial is
-- ever applied silently.

-- ============================================================================
-- Workspace detection (shared with angular-gemini/angular-default)
-- ============================================================================

---@type table<string, boolean>
local workspace_cache = {}

local function path_exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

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
  local project_json = vim.fs.joinpath(dir, "project.json")
  if path_exists(project_json) and file_contains(project_json, { '"@angular', '"@nx/angular' }) then
    return true
  end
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
  local chain, result, current = {}, false, dir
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

local function is_angular_workspace(bufnr)
  local buf_name = vim.api.nvim_buf_get_name(bufnr)
  local dir = buf_name ~= "" and vim.fs.dirname(buf_name) or (vim.uv.cwd() or "")
  return is_angular_dir(dir)
end

-- ============================================================================
-- Small helpers
-- ============================================================================

local ANGULAR_MARKERS = { "@Component(", "@Directive(", "@Pipe(", "@Injectable(", "@NgModule(" }

---Cached mtime key so repeated checks on the same file are free.
---@type table<string, integer>
local decorator_cache = {}

---@param path string
---@return boolean
local function file_has_angular_decorator(path)
  local stat = vim.uv.fs_stat(path)
  local key = stat and (stat.mtime.sec * 1000000000 + stat.mtime.nsec) or -1
  if decorator_cache[path] == key then
    return true
  end
  if decorator_cache[path] ~= nil and decorator_cache[path] ~= key then
    decorator_cache[path] = nil
  end
  local lines
  local b = vim.fn.bufnr(path)
  if b > 0 and vim.api.nvim_buf_is_loaded(b) then
    lines = vim.api.nvim_buf_get_lines(b, 0, -1, false)
  else
    local ok, read = pcall(vim.fn.readfile, path)
    if not ok then
      return false
    end
    lines = read
  end
  for _, line in ipairs(lines) do
    for _, marker in ipairs(ANGULAR_MARKERS) do
      if line:find(marker, 1, true) then
        decorator_cache[path] = key
        return true
      end
    end
  end
  return false
end

---UTF-16 code-unit length of a string prefix (for synthesize ranges).
local function utf16_len(s)
  local n, i = 0, 1
  while i <= #s do
    local b = s:byte(i)
    if b < 0x80 then
      n = n + 1
      i = i + 1
    elseif b < 0xE0 then
      n = n + 1
      i = i + 2
    elseif b < 0xF0 then
      n = n + 1
      i = i + 3
    else
      n = n + 2
      i = i + 4
    end
  end
  return n
end

---vim.defer_fn handles are cancel functions (older code assumed timers).
local function stop_timer(t)
  if type(t) == "function" then
    pcall(t)
  elseif type(t) == "table" and t.stop then
    pcall(function()
      t:stop()
    end)
  end
end

local function client_supports(client, method, bufnr)
  local ok, supported = pcall(function()
    return client:supports_method(method, bufnr)
  end)
  return ok and supported == true
end

local function rename_clients(bufnr)
  local out = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if client_supports(client, "textDocument/rename", bufnr) then
      out[#out + 1] = client
    end
  end
  return out
end

---@param clients table[] attached clients to look up by name
local function find_client(clients, name)
  for _, c in ipairs(clients) do
    if c.name == name then
      return c
    end
  end
end

---Authority order for deterministic merge: angularls (templates) first,
---then vtsls (TS), then anything else by name.
local function authority_order(clients)
  local order = { angularls = 1, vtsls = 2 }
  local sorted = {}
  for i, c in ipairs(clients) do
    sorted[i] = c
  end
  table.sort(sorted, function(a, b)
    local oa, ob = order[a.name] or 3, order[b.name] or 3
    if oa ~= ob then
      return oa < ob
    end
    return a.name < b.name
  end)
  return sorted
end

-- ============================================================================
-- Edit collector: dedupe + overlap rejection (both zero-width directions)
-- ============================================================================

local function new_collector()
  local c = { seen = {}, accepted = {}, changes = {} }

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
    local function empty(r)
      return r.start.line == r["end"].line and r.start.character == r["end"].character
    end
    if empty(r1) and pos_le(r2.start, r1.start) and pos_le(r1.start, r2["end"]) then
      return true
    end
    if empty(r2) and pos_le(r1.start, r2.start) and pos_le(r2.start, r1["end"]) then
      return true
    end
    return false
  end

  function c.add(uri, range, text)
    if type(range) ~= "table" or type(range.start) ~= "table" or type(range["end"]) ~= "table" then
      return
    end
    local key = string.format(
      "%s|%d:%d-%d:%d|%s",
      uri,
      range.start.line,
      range.start.character,
      range["end"].line,
      range["end"].character,
      text
    )
    if c.seen[key] then
      return
    end
    local list = c.accepted[uri]
    if not list then
      list = {}
      c.accepted[uri] = list
    end
    for _, r in ipairs(list) do
      if overlaps(range, r) then
        return
      end
    end
    c.seen[key] = true
    list[#list + 1] = range
    c.changes[uri] = c.changes[uri] or {}
    c.changes[uri][#c.changes[uri] + 1] = { range = range, newText = text }
  end

  function c.add_result(result)
    if type(result) ~= "table" then
      return
    end
    if result.changes then
      for uri, edits in pairs(result.changes) do
        for _, edit in ipairs(edits) do
          c.add(uri, edit.range, edit.newText)
        end
      end
    end
    if result.documentChanges then
      for _, dc in ipairs(result.documentChanges) do
        local uri = dc.textDocument and dc.textDocument.uri
        if uri and dc.edits then
          for _, edit in ipairs(dc.edits) do
            c.add(uri, edit.range, edit.newText)
          end
        end
      end
    end
  end

  return c
end

-- ============================================================================
-- Rename fan-out with per-client deadlines. on_done(results, timed_out):
-- results[i] = { client=..., result=... } for every responding client.
-- ============================================================================

local function collect(clients, params, bufnr, new_name, on_done)
  local results = {}
  local timed_out = {}
  local remaining = #clients
  local finished = false

  local function finish()
    if finished then
      return
    end
    finished = true
    on_done(results, timed_out)
  end

  if remaining == 0 then
    finish()
    return
  end

  for _, client in ipairs(clients) do
    local done = false
    local deadline = client.name == "angularls" and 9000 or 5000
    local timer = vim.defer_fn(function()
      if done then
        return
      end
      done = true
      timed_out[#timed_out + 1] = client.name
      remaining = remaining - 1
      if remaining <= 0 then
        finish()
      end
    end, deadline)

    local function on_response(result)
      if done then
        return
      end
      done = true
      stop_timer(timer)
      results[#results + 1] = { client = client, result = result }
      remaining = remaining - 1
      if remaining <= 0 then
        finish()
      end
    end

    local req_params = vim.tbl_extend("force", vim.deepcopy(params), { newName = new_name })
    local sent = false
    local ok, ret = pcall(function()
      return client:request("textDocument/rename", req_params, function(_, result)
        on_response(result)
      end, bufnr)
    end)
    sent = ok and ret ~= nil and ret ~= false
    if not sent then
      on_response(nil)
    end
  end
end

---Merge collected results in authority order into `collector`.
local function merge_results(collector, results)
  local by_client = {}
  for _, r in ipairs(results) do
    by_client[r.client] = r.result
  end
  local clients = vim.tbl_map(function(r)
    return r.client
  end, results)
  for _, client in ipairs(authority_order(clients)) do
    collector.add_result(by_client[client])
  end
end

-- ============================================================================
-- Hidden buffer loading (for expansion + definition anchoring)
-- ============================================================================

---Attach `client` to a hidden buffer for `path`. Tracked temps must be
---unloaded by the caller via unload_temps.
local function attach_hidden(path, client, temps)
  if not client or not client.id then
    return
  end
  local existing = vim.fn.bufnr(path)
  local was_loaded = existing > 0 and vim.api.nvim_buf_is_loaded(existing)
  local b = vim.fn.bufadd(path)
  if not was_loaded then
    temps[b] = true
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
  if not vim.lsp.buf_is_attached(b, client.id) then
    pcall(vim.lsp.buf_attach_client, b, client.id)
  end
  return b
end

local function unload_temps(temps, keep_bufnr)
  for b in pairs(temps) do
    if vim.api.nvim_buf_is_valid(b) and vim.api.nvim_buf_is_loaded(b) and b ~= keep_bufnr then
      if vim.bo[b].modified then
        vim.bo[b].buflisted = true
      else
        pcall(vim.api.nvim_buf_delete, b, { unload = true })
      end
    end
  end
end

---Barrier: documentSymbol-ping each {client, bufnr} pair. Pinging a newly
---loaded buffer (not just the origin) forces its project/script-info to be
---created server-side before the response, which didOpen alone does not.
local function ping_requests(requests, done)
  local pending, called = 0, false
  local function step()
    pending = pending - 1
    if pending <= 0 and not called then
      called = true
      done()
    end
  end
  for _, req in ipairs(requests) do
    local client, bufnr = req.client, req.bufnr
    if client and client_supports(client, "textDocument/documentSymbol", bufnr) then
      pending = pending + 1
      local settled = false
      local timer = vim.defer_fn(function()
        if not settled then
          settled = true
          step()
        end
      end, 4000)
      local sent = false
      local ok, ret = pcall(function()
        return client:request("textDocument/documentSymbol", {
          textDocument = { uri = vim.uri_from_bufnr(bufnr) },
        }, function()
          if not settled then
            settled = true
            stop_timer(timer)
            step()
          end
        end, bufnr)
      end)
      sent = ok and ret ~= nil and ret ~= false
      if not sent then
        settled = true
        stop_timer(timer)
        step()
      end
    end
  end
  if pending == 0 then
    done()
  end
end

local function ping_clients(clients, bufnr, done)
  local requests = {}
  for _, client in ipairs(clients) do
    requests[#requests + 1] = { client = client, bufnr = bufnr }
  end
  ping_requests(requests, done)
end

-- Projects (directories) already force-loaded into the servers this
-- session: once loaded, pass 1 covers them and expansion is skipped.
---@type table<string, boolean>
local loaded_project_dirs = {}

-- ============================================================================
-- ripgrep coverage (started in parallel with the rename fan-out)
-- ============================================================================

local function start_rg(root, word)
  local state = { ready = false, files = {} }
  if vim.fn.exepath("rg") == "" or word == "" then
    state.ready = true
    return state
  end
  vim.system({
    "rg",
    "-l",
    "-w",
    "--fixed-strings",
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
    "!bundle/**",
    "-g",
    "*.{ts,tsx,mts,cts,js,jsx,mjs,cjs,html}",
    word,
    root,
  }, { text = true }, function(obj)
    vim.schedule(function()
      local seen, files = {}, {}
      for _, p in ipairs(vim.split(obj.stdout or "", "\n", { trimempty = true })) do
        local abs = vim.fn.fnamemodify(p, ":p")
        if not seen[abs] then
          seen[abs] = true
          files[#files + 1] = abs
        end
      end
      state.files = files
      state.ready = true
    end)
  end)
  return state
end

---Files from rg whose path got no edits at all.
local function uncovered_files(rg_files, changes)
  local out = {}
  for _, path in ipairs(rg_files) do
    if not changes[vim.uri_from_fname(path)] then
      out[#out + 1] = path
    end
  end
  return out
end

local function get_file_lines(path)
  local b = vim.fn.bufnr(path)
  if b > 0 and vim.api.nvim_buf_is_loaded(b) then
    return vim.api.nvim_buf_get_lines(b, 0, -1, false)
  end
  local ok, read = pcall(vim.fn.readfile, path)
  return ok and read or {}
end

---Can this symbol be referenced from other files at all? Only then is
---rg-expansion worth loading candidate projects. Component members and
---plain locals cannot (other files' same-named symbols are unrelated),
---which keeps the common template-member rename at pass-1 latency.
local function expansion_relevant(path, line_no, word)
  if not path or path == "" or path:match("%.html$") then
    return false
  end
  local lines = get_file_lines(path)
  local anchor_line = line_no and lines[line_no + 1] or ""
  if anchor_line:match("^%s*export") or anchor_line:match("%sexport%s") then
    return true
  end
  for _, line in ipairs(lines) do
    if line:match("^%s*import") and line:find(word, 1, true) then
      return true
    end
  end
  if file_has_angular_decorator(path) then
    return false
  end
  -- Lua patterns have no alternation/optional groups: spell them out.
  local w = vim.pesc(word)
  if
    anchor_line:match("^%s*let%s+" .. w .. "%f[^%w_$]")
    or anchor_line:match("^%s*var%s+" .. w .. "%f[^%w_$]")
    or anchor_line:match("^%s*const%s+" .. w .. "%f[^%w_$]")
    or anchor_line:match("^%s*function%s+" .. w .. "%f[^%w_$]")
  then
    return false
  end
  return true
end

-- ============================================================================
-- Synthesized template edits for the private-member blind spot, scoped to
-- the component's own paired external template(s) only.
-- ============================================================================

local function paired_templates(ts_path)
  local out, seen = {}, {}
  local function add(p)
    if p and not seen[p] and path_exists(p) then
      seen[p] = true
      out[#out + 1] = p
    end
  end
  local lines
  local b = vim.fn.bufnr(ts_path)
  if b > 0 and vim.api.nvim_buf_is_loaded(b) then
    lines = vim.api.nvim_buf_get_lines(b, 0, -1, false)
  else
    local ok, read = pcall(vim.fn.readfile, ts_path)
    lines = ok and read or {}
  end
  for _, line in ipairs(lines) do
    local rel = line:match("templateUrl%s*=%s*['\"]([^'\"]+)['\"]")
    if rel then
      add(vim.fn.fnamemodify(vim.fs.joinpath(vim.fs.dirname(ts_path), rel), ":p"))
    end
  end
  add(vim.fn.fnamemodify(ts_path:gsub("%.ts$", ".html"), ":p"))
  return out
end

---Occurrences of `word` in `path` that look like component-member references
---in a template (not attribute names, refs, or `.member` of something else).
---Returns nil if the template shadows the name (@let/#ref), meaning its
---occurrences are not safe to rewrite.
local function template_occurrences(path, word)
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok then
    return nil
  end
  local joined = table.concat(lines, "\n")
  if joined:find("@let%s+" .. vim.pesc(word)) or joined:find("#" .. vim.pesc(word) .. "[%s%>%]%)]") then
    return nil
  end
  local occ = {}
  for li, line in ipairs(lines) do
    local init = 1
    while true do
      local s, e = line:find(word, init, true)
      if not s then
        break
      end
      local prev = s > 1 and line:sub(s - 1, s - 1) or ""
      local nextc = line:sub(e + 1, e + 1)
      -- Preceding char must look like an expression start, not member access
      -- (`.x`), attribute name (`-x`, `x=` handled by next below), or identifier.
      local prev_ok = prev == "" or prev:match("[%s%(%[%{%!%|%?:;,='\"`]")
      local next_ok = nextc == "" or not nextc:match("[%w_$]")
      if prev_ok and next_ok then
        occ[#occ + 1] = {
          line = li - 1,
          start = utf16_len(line:sub(1, s - 1)),
          finish = utf16_len(line:sub(1, e)),
        }
      end
      init = e + 1
    end
  end
  return occ
end

-- ============================================================================
-- Main rename flow
-- ============================================================================

function M.rename_symbol()
  local bufnr = vim.api.nvim_get_current_buf()
  local buf_name = vim.api.nvim_buf_get_name(bufnr)
  local ft = vim.bo[bufnr].filetype
  local is_template = ft == "htmlangular" or ft == "angular" or buf_name:match("%.html$") ~= nil
  local in_angular_file = (not is_template) and buf_name ~= "" and file_has_angular_decorator(buf_name)
  local needs_angular = is_template or in_angular_file

  -- Ensure angularls is attached (and initialized) before we snapshot the
  -- client list, when this rename plausibly needs it.
  if needs_angular and is_angular_workspace(bufnr) then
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
    vim.wait(2500, function()
      for _, c in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
        if c.name == "angularls" and c.initialized then
          return true
        end
      end
      return false
    end, 100)
  end

  local all_clients = rename_clients(bufnr)
  if #all_clients == 0 then
    vim.lsp.buf.rename()
    return
  end

  -- Authority partitioning: templates → angularls only; plain TS files →
  -- everything except angularls; Angular component files → all of them.
  local angular_client = find_client(all_clients, "angularls")
  local vtsls_client = find_client(all_clients, "vtsls")
  local query_clients
  if is_template and angular_client then
    query_clients = { angular_client }
  elseif needs_angular then
    query_clients = all_clients
  else
    query_clients = {}
    for _, c in ipairs(all_clients) do
      if c.name ~= "angularls" then
        query_clients[#query_clients + 1] = c
      end
    end
    if #query_clients == 0 then
      query_clients = all_clients
    end
  end

  local params = vim.lsp.util.make_position_params(0, "utf-16")
  local cword = vim.fn.expand("<cword>")

  -- prepareRename on the primary authority (angular in templates, vtsls
  -- elsewhere): validates renameability and yields the true range/placeholder.
  local preparer = is_template and angular_client or (vtsls_client or query_clients[1])
  local function prompt_with(default_name)
    if not default_name or default_name == "" then
      vim.notify("[LSP] Rename: not a renameable symbol here", vim.log.levels.WARN)
      return
    end
    vim.ui.input({ prompt = "New name: ", default = default_name }, function(new_name)
      if not new_name or new_name == "" or new_name == default_name then
        return
      end
      M._execute(bufnr, params, default_name, new_name, query_clients, angular_client, vtsls_client)
    end)
  end

  if preparer and client_supports(preparer, "textDocument/prepareRename", bufnr) then
    local settled = false
    local timer = vim.defer_fn(function()
      if not settled then
        settled = true
        prompt_with(cword)
      end
    end, 800)
    local sent = false
    local ok, ret = pcall(function()
      return preparer:request("textDocument/prepareRename", params, function(err, result)
        if settled then
          return
        end
        settled = true
        stop_timer(timer)
        if err then
          prompt_with(cword)
        elseif result == nil then
          prompt_with(nil)
        else
          local range = result.range or result
          local placeholder = result.placeholder
          if not placeholder and range and range.start then
            local line = vim.api.nvim_buf_get_lines(bufnr, range.start.line, range.start.line + 1, false)[1] or ""
            -- ASCII fast path (identifiers are ASCII in practice).
            placeholder = line:sub(range.start.character + 1, range["end"].character)
          end
          prompt_with(placeholder and placeholder ~= "" and placeholder or cword)
        end
      end, bufnr)
    end)
    sent = ok and ret ~= nil and ret ~= false
    if not sent then
      settled = true
      stop_timer(timer)
      prompt_with(cword)
    end
  else
    prompt_with(cword)
  end
end

---@package
function M._execute(bufnr, params, old_name, new_name, query_clients, angular_client, vtsls_client)
  local start_tick = vim.api.nvim_buf_get_changedtick(bufnr)
  local temps = {}
  local collector = new_collector()
  local applied = false

  local root = (angular_client and angular_client.root_dir)
    or (vtsls_client and vtsls_client.root_dir)
    or vim.fs.root(bufnr, { "nx.json", "angular.json", "tsconfig.base.json", ".git" })
    or vim.uv.cwd()
  root = vim.fn.fnamemodify(root, ":p"):gsub("/$", "")

  -- ripgrep runs concurrently with the server fan-out.
  local rg = start_rg(root, old_name)

  local function cleanup()
    unload_temps(temps, bufnr)
  end

  local function abort(msg)
    if applied then
      return
    end
    applied = true
    cleanup()
    vim.notify(msg, vim.log.levels.WARN)
  end

  local function apply(warn_uncovered)
    if applied then
      return
    end
    applied = true
    if vim.tbl_isempty(collector.changes) then
      cleanup()
      vim.notify("[LSP] Rename: no server returned edits", vim.log.levels.WARN)
      return
    end
    if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_get_changedtick(bufnr) ~= start_tick then
      cleanup()
      vim.notify("[LSP] Rename aborted: buffer changed while computing", vim.log.levels.WARN)
      return
    end
    vim.lsp.util.apply_workspace_edit({ changes = collector.changes }, "utf-16")
    cleanup()
    if warn_uncovered and #warn_uncovered > 0 then
      local names = {}
      for i, p in ipairs(warn_uncovered) do
        if i <= 3 then
          names[#names + 1] = vim.fn.fnamemodify(p, ":.")
        end
      end
      local extra = #warn_uncovered > 3 and (" (+" .. (#warn_uncovered - 3) .. " more)") or ""
      vim.notify(
        "[LSP] Rename applied, but these matched files got no edits: " .. table.concat(names, ", ") .. extra,
        vim.log.levels.WARN
      )
    end
  end

  local function vtsls_alias_detected(results)
    local pattern = "^" .. vim.pesc(old_name) .. "%s+as%s+" .. vim.pesc(new_name) .. "$"
    for _, r in ipairs(results) do
      if r.client.name == "vtsls" and type(r.result) == "table" then
        local function scan(edits)
          for _, e in ipairs(edits or {}) do
            if e.newText and e.newText:match(pattern) then
              return true
            end
          end
          return false
        end
        if r.result.changes then
          for _, edits in pairs(r.result.changes) do
            if scan(edits) then
              return true
            end
          end
        end
        if r.result.documentChanges then
          for _, dc in ipairs(r.result.documentChanges) do
            if scan(dc.edits) then
              return true
            end
          end
        end
      end
    end
    return false
  end

  local function definition_location(clients, on_loc)
    local remaining = #clients
    local best, fallback, done = nil, nil, false
    local function finish()
      if not done then
        done = true
        on_loc(best or fallback)
      end
    end
    local timer = vim.defer_fn(finish, 3000)
    local function step()
      remaining = remaining - 1
      if remaining <= 0 then
        stop_timer(timer)
        finish()
      end
    end
    for _, client in ipairs(clients) do
      local sent = false
      local ok, ret = pcall(function()
        return client:request("textDocument/definition", params, function(_, res)
          if type(res) == "table" then
            local loc = res.uri and res or res[1]
            if loc and loc.targetUri then
              loc = { uri = loc.targetUri, range = loc.targetSelectionRange or loc.targetRange }
            end
            if loc and loc.uri and loc.range then
              if client.name == "vtsls" and loc.uri ~= vim.uri_from_bufnr(bufnr) and not best then
                best = loc
              elseif not fallback then
                fallback = loc
              end
            end
          end
          step()
        end, bufnr)
      end)
      sent = ok and ret ~= nil and ret ~= false
      if not sent then
        step()
      end
    end
    if remaining == 0 then
      stop_timer(timer)
      finish()
    end
  end

  ---Expansion + synthesis + apply, shared by both anchors.
  local function settle(anchor_params, anchor_path)
    local function with_coverage()
      if not rg.ready then
        vim.defer_fn(with_coverage, 20)
        return
      end
      local uncovered = uncovered_files(rg.files, collector.changes)
      -- Filter out files already in loaded projects: if such a file still
      -- has no edits after pass 2, re-loading won't help; final warn
      -- covers it. (Pass-1 coverage already reflects loaded projects.)
      local finish_with_synthesis
      local function maybe_expand(cands)
        if #cands == 0 then
          finish_with_synthesis(cands)
          return
        end
        -- Expansion buffers intentionally stay loaded for the session
        -- (invisible, unlisted): the servers keep those projects, so the
        -- next rename is pass-1 complete. `keep` is never unloaded.
        local to_load, ping_targets, ping_dirs = {}, {}, {}
        local keep = {}
        local function add_ping(client, buf, dir)
          if buf and not ping_dirs[dir] then
            ping_dirs[dir] = true
            ping_targets[#ping_targets + 1] = { client = client, bufnr = buf }
          end
        end
        for _, path in ipairs(cands) do
          if #to_load >= 48 then
            break
          end
          local dir = vim.fs.dirname(path)
          if loaded_project_dirs[dir] then
            -- already loaded once; server pass already had its chance
          elseif path:match("%.html$") then
            if angular_client then
              add_ping(angular_client, attach_hidden(path, angular_client, keep), dir)
              local sibling = path:gsub("%.html$", ".ts")
              if path_exists(sibling) then
                add_ping(angular_client, attach_hidden(sibling, angular_client, keep), dir)
              end
            end
            to_load[#to_load + 1] = path
          else
            if vtsls_client then
              add_ping(vtsls_client, attach_hidden(path, vtsls_client, keep), dir)
            end
            to_load[#to_load + 1] = path
          end
        end
        if #to_load == 0 then
          finish_with_synthesis(cands)
          return
        end
        for _, path in ipairs(to_load) do
          loaded_project_dirs[vim.fs.dirname(path)] = true
        end
        ping_requests(ping_targets, function()
          -- Configured-project loading is asynchronous server-side and a
          -- ping on an inferred project answers too eagerly. Poll the
          -- rename itself (cheap once programs are cached, dedupe makes
          -- re-merging idempotent) until loaded consumers show up.
          local loaded_set = {}
          for _, p in ipairs(to_load) do
            loaded_set[p] = true
          end
          local deadline = vim.uv.now() + 12000
          local last_progress = vim.uv.now()
          local function attempt()
            collect(query_clients, anchor_params, bufnr, new_name, function(results2, timed_out2)
              if #timed_out2 > 0 then
                abort("[LSP] Rename aborted: " .. table.concat(timed_out2, ", ") .. " timed out during expansion")
                return
              end
              local before = 0
              for _, edits in pairs(collector.changes) do
                before = before + #edits
              end
              merge_results(collector, results2)
              local after = 0
              for _, edits in pairs(collector.changes) do
                after = after + #edits
              end
              if after > before then
                last_progress = vim.uv.now()
              end
              local still = uncovered_files(rg.files, collector.changes)
              local pending = false
              for _, p in ipairs(still) do
                if loaded_set[p] then
                  pending = true
                  break
                end
              end
              -- Stop on deadline, or when loaded projects have stopped
              -- making progress (remaining hits are false positives).
              if pending and vim.uv.now() < deadline and vim.uv.now() - last_progress < 4000 then
                vim.defer_fn(attempt, 300)
              else
                finish_with_synthesis(still)
              end
            end)
          end
          attempt()
        end)
      end

      finish_with_synthesis = function(still_uncovered)
        -- Private-member blind spot: synthesize edits in the component's
        -- paired template(s) for occurrences the server missed.
        local templates = {}
        if anchor_path and anchor_path:match("%.html$") then
          templates = { anchor_path }
        elseif anchor_path and anchor_path:match("%.ts$") then
          templates = paired_templates(anchor_path)
        end
        do
          for _, tpl in ipairs(templates) do
            local uri = vim.uri_from_fname(tpl)
            local occ = template_occurrences(tpl, old_name)
            if occ then
              for _, o in ipairs(occ) do
                local already = false
                for _, r in ipairs(collector.accepted[uri] or {}) do
                  if
                    r.start.line == o.line
                    and r.start.character <= o.start
                    and o.finish <= r["end"].character
                    and r.start.line == r["end"].line
                  then
                    already = true
                    break
                  end
                end
                if not already then
                  collector.add(uri, {
                    start = { line = o.line, character = o.start },
                    ["end"] = { line = o.line, character = o.finish },
                  }, new_name)
                end
              end
            end
          end
        end
        apply(still_uncovered)
      end

      if not expansion_relevant(anchor_path, anchor_params.position and anchor_params.position.line, old_name) then
        finish_with_synthesis({})
        return
      end
      maybe_expand(uncovered)
    end
    with_coverage()
  end

  collect(query_clients, params, bufnr, new_name, function(results, timed_out)
    if #timed_out > 0 then
      abort("[LSP] Rename aborted: " .. table.concat(timed_out, ", ") .. " did not respond (nothing changed)")
      return
    end
    merge_results(collector, results)

    if vtsls_alias_detected(results) then
      -- Cursor was on an imported usage: vtsls produced a local alias.
      -- Re-anchor at the declaration for one coherent global rename.
      local saved = new_collector()
      merge_results(
        saved,
        vim.tbl_filter(function(r)
          return r.client.name == "angularls"
        end, results)
      )
      definition_location(query_clients, function(loc)
        if not loc then
          collector = saved
          settle(params, vim.api.nvim_buf_get_name(bufnr))
          return
        end
        local def_path = vim.uri_to_fname(loc.uri)
        local def_params = {
          textDocument = { uri = loc.uri },
          position = { line = loc.range.start.line, character = loc.range.start.character },
        }
        for _, c in ipairs(query_clients) do
          attach_hidden(def_path, c, temps)
        end
        ping_clients(query_clients, bufnr, function()
          collect(query_clients, def_params, bufnr, new_name, function(results2, timed_out2)
            if #timed_out2 > 0 then
              abort("[LSP] Rename aborted: " .. table.concat(timed_out2, ", ") .. " timed out at declaration")
              return
            end
            local fresh = new_collector()
            merge_results(fresh, results2)
            if vim.tbl_isempty(fresh.changes) then
              fresh = saved
            end
            collector = fresh
            settle(def_params, def_path)
          end)
        end)
      end)
      return
    end

    settle(params, vim.api.nvim_buf_get_name(bufnr))
  end)
end

-- ============================================================================
-- vtsls integration (Angular TS plugin + rename key), drop-in replacement
-- for angular-default's vtsls_options minus the ineffective root override.
-- ============================================================================

M.vtsls_options = function(_, opts)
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
      function()
        M.rename_symbol()
      end,
      desc = "Rename variable",
    })
  end
end

M.dir_is_angular = dir_is_angular
M.is_angular_dir = is_angular_dir

M.setup = function()
  if M.__loaded then
    return
  end
  M.__loaded = true
  vim.api.nvim_create_autocmd({ "BufWritePost", "BufNewFile", "BufDelete" }, {
    pattern = { "angular.json", "nx.json", "project.json", "package.json" },
    group = vim.api.nvim_create_augroup("AngularWorkspaceCache", { clear = true }),
    callback = function()
      workspace_cache = {}
      decorator_cache = {}
    end,
  })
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
