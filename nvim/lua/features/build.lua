-- async project build: detect project type, run build, stream its output into
-- a quickfix list as printed, its diagnostics as jumpable entries

local M = {}

local scan_runner = require 'features.scan-runner'

---@param dir string
---@return string runner 'bun', 'pnpm', 'yarn', or 'npm'
local function detect_pkg_runner(dir)
  if vim.fn.filereadable(dir .. '/bun.lock') == 1 or vim.fn.filereadable(dir .. '/bun.lockb') == 1 then
    return 'bun'
  elseif vim.fn.filereadable(dir .. '/pnpm-lock.yaml') == 1 then
    return 'pnpm'
  elseif vim.fn.filereadable(dir .. '/yarn.lock') == 1 then
    return 'yarn'
  end
  return 'npm'
end

---@param dir string
---@return string[] cmd
local function tsc_cmd(dir)
  local runner = detect_pkg_runner(dir)
  if runner == 'bun' then
    return { 'bun', 'run', 'tsc', '--noEmit', '--pretty', 'false' }
  elseif runner == 'pnpm' then
    return { 'pnpm', 'exec', 'tsc', '--noEmit', '--pretty', 'false' }
  elseif runner == 'yarn' then
    return { 'yarn', 'tsc', '--noEmit', '--pretty', 'false' }
  end
  return { 'npx', 'tsc', '--noEmit', '--pretty', 'false' }
end

--- the project's `check` script (eslint + tsc)
---@param dir string
---@return string[] cmd
local function check_cmd(dir)
  local runner = detect_pkg_runner(dir)
  if runner == 'bun' then
    return { 'bun', 'run', 'check' }
  elseif runner == 'pnpm' then
    return { 'pnpm', 'run', 'check' }
  elseif runner == 'yarn' then
    return { 'yarn', 'check' }
  end
  return { 'npm', 'run', 'check' }
end

--- a solution between the .csproj directory and cwd wins over the project
---@param csproj_dir string directory containing the matched .csproj
---@return string target path to build
local function find_dotnet_target(csproj_dir)
  local cwd = vim.fn.getcwd()
  local dir = csproj_dir

  while #dir >= #cwd do
    for _, ext in ipairs { '*.slnx', '*.sln' } do
      local matches = vim.fn.glob(dir .. '/' .. ext, false, true)
      for _, path in ipairs(matches) do
        -- skip build variants (.ci.slnx, .build.sln, .test.sln, etc)
        if not vim.fs.basename(path):match '%.[%l][%w]*%.slnx?$' then
          return path
        end
      end
    end
    local parent = vim.fn.fnamemodify(dir, ':h')
    if parent == dir then
      break
    end
    dir = parent
  end

  local csproj = vim.fn.glob(csproj_dir .. '/*.csproj', false, true)
  return csproj[1] or csproj_dir
end

-- build commands keyed by root marker file
-- each entry: { marker, cmd (table or function(dir)->table), efm }
-- checked in priority order; first match wins (unless Makefile, which extracts targets)
local build_configs = {
  {
    marker = 'go.mod',
    cmd = { 'go', 'vet', './...' },
    efm = 'vet: %f:%l:%c: %m,vet: %f:%l: %m,%f:%l:%c: %m,%f:%l: %m,%-G# %.%#,%-G%.%#',
  },
  {
    marker = 'Cargo.toml',
    -- short format puts each diagnostic on one line; the default spans several
    cmd = { 'cargo', 'check', '--all-targets', '--message-format=short' },
    efm = '%f:%l:%c: %trror[E%n]: %m,%f:%l:%c: %trror: %m,%f:%l:%c: %tarning: %m,%-G%.%#',
  },
  {
    marker = 'build.zig',
    cmd = { 'zig', 'build' },
    efm = '%f:%l:%c: %trror: %m,%-G%.%#',
  },
  {
    marker = 'vite.config.*',
    cmd = check_cmd, -- resolved at runtime from the matched directory
    efm = '%f:%l:%c: ERROR: %m,%f:%l:%c: error: %m,%f:%l:%c: warning: %m,%-G%.%#',
  },
  {
    marker = 'tsconfig.json',
    cmd = tsc_cmd, -- resolved at runtime from the matched directory
    efm = '%f(%l\\,%c): error TS%n: %m,%f(%l\\,%c): warning TS%n: %m',
  },
  {
    marker = '*.csproj',
    cmd = function(dir)
      return { 'dotnet', 'build', find_dotnet_target(dir), '--no-incremental', '-consoleloggerparameters:NoSummary' }
    end,
    efm = '%f(%l\\,%c): %trror %m,%f(%l\\,%c): %tarning %m',
  },
}

-- substrings that mark a make target or package script as a build, so bare
-- 'check' and prefixed variants ('typecheck', 'lint-check') both match. the
-- runner waits for exit, so a server or watcher (`dev`, `serve`) stays out
local build_name_parts = { 'build', 'compile', 'check' }

---@param names string[]
---@param whole_names table<string, true> names matched whole, so 'all' leaves 'install' out
---@return string[] build names, broader (fewer hyphens) first
local function build_names(names, whole_names)
  local targets = {}
  local seen = {}
  for _, name in ipairs(names) do
    local name_lower = name:lower()
    if whole_names[name_lower] and not seen[name] then
      seen[name] = true
      table.insert(targets, name)
    end
    for _, part in ipairs(build_name_parts) do
      if name_lower:find(part, 1, true) and not seen[name] then
        seen[name] = true
        table.insert(targets, name)
        break
      end
    end
  end
  -- sort by fewest segments (hyphens) so broader targets appear first
  table.sort(targets, function(a, b)
    local _, a_seps = a:gsub('-', '')
    local _, b_seps = b:gsub('-', '')
    if a_seps ~= b_seps then
      return a_seps < b_seps
    end
    return a < b
  end)
  return targets
end

---@param makefile_path string
---@return string[] targets
local function parse_make_build_targets(makefile_path)
  local names = {}
  for _, line in ipairs(vim.fn.readfile(makefile_path)) do
    -- `target-name:` at line start; dot-prefixed specials (.PHONY) excluded
    local target = line:match '^([a-zA-Z][a-zA-Z0-9_-]*):'
    if target then
      table.insert(names, target)
    end
  end
  return build_names(names, { all = true, debug = true })
end

---@param cfg table
---@param dir string
---@return table resolved config with cmd as table and build_dir set
local function resolve_config(cfg, dir)
  local cmd = type(cfg.cmd) == 'function' and cfg.cmd(dir) or cfg.cmd
  return { cmd = cmd, efm = cfg.efm, build_dir = dir }
end

---@param dir string
---@return table|nil resolved config with build_dir
local function check_dir_for_markers(dir)
  for _, cfg in ipairs(build_configs) do
    if cfg.marker:find '%*' then
      local matches = vim.fn.glob(dir .. '/' .. cfg.marker, false, true)
      if #matches > 0 then
        return resolve_config(cfg, dir)
      end
    else
      if vim.fn.filereadable(dir .. '/' .. cfg.marker) == 1 then
        return resolve_config(cfg, dir)
      end
    end
  end
  return nil
end

--- the current buffer's directory up to cwd, nearest first. cwd alone for
--- special buffers (oil, terminal, dashboard), whose expand() paths
--- are unusable, and for files outside cwd
---@return string[]
local function search_dirs()
  local cwd = vim.fn.getcwd()
  local dirs = {}
  local buf_file = vim.bo.buftype == '' and vim.fn.expand '%:p' or ''
  if buf_file ~= '' and buf_file:find(cwd, 1, true) == 1 then
    local dir = vim.fn.fnamemodify(buf_file, ':h')
    while #dir > #cwd do
      table.insert(dirs, dir)
      local parent = vim.fn.fnamemodify(dir, ':h')
      if parent == dir then
        break
      end
      dir = parent
    end
  end
  table.insert(dirs, cwd)
  return dirs
end

---@return table|nil config for the nearest language-specific marker
local function detect_build()
  for _, dir in ipairs(search_dirs()) do
    local cfg = check_dir_for_markers(dir)
    if cfg then
      return cfg
    end
  end
  return nil
end

---@return string|nil dir of the nearest package.json, string[] its build scripts
local function package_scripts()
  for _, dir in ipairs(search_dirs()) do
    local path = dir .. '/package.json'
    if vim.fn.filereadable(path) == 1 then
      local ok, pkg = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), '\n'))
      if not ok or type(pkg) ~= 'table' or type(pkg.scripts) ~= 'table' then
        return dir, {}
      end
      -- no `debug`: as a package script it usually starts an inspector and never exits
      return dir, build_names(vim.tbl_keys(pkg.scripts), { all = true })
    end
  end
  return nil, {}
end

---@return string|nil dir of the nearest makefile, string|nil its path
local function nearest_makefile()
  for _, dir in ipairs(search_dirs()) do
    -- the order GNU make itself looks in
    for _, name in ipairs { 'GNUmakefile', 'makefile', 'Makefile' } do
      local path = dir .. '/' .. name
      if vim.fn.filereadable(path) == 1 then
        return dir, path
      end
    end
  end
  return nil, nil
end

---@param str string
---@return string
local function strip_ansi(str)
  return (str:gsub('\027%[[0-?]*[ -/]*[@-~]', ''))
end

--- only shortens notification text; execution uses the full cmd
---@param arg string
---@return boolean
local function is_path_arg(arg)
  return arg:find '^/' or arg:find '^%./' or arg:find '^%.%./' or arg:find '^~/' or arg:find('/', 1, true)
end

---@param cmd string[]
---@return string
local function format_cmd_for_display(cmd)
  local parts = {}
  for _, arg in ipairs(cmd) do
    if not is_path_arg(arg) then
      table.insert(parts, arg)
    end
  end
  return table.concat(parts, ' ')
end

---@param cmd_str string
---@return table|nil
local function start_build_progress(cmd_str)
  local ok, progress = pcall(require, 'fidget.progress')
  if not ok then
    return nil
  end

  return progress.handle.create {
    message = cmd_str,
    lsp_client = { name = 'build' },
  }
end

-- directories to skip when hunting for a real path in a monorepo
local ignore_dirs = { ['node_modules'] = true, ['.git'] = true, ['dist'] = true, ['build'] = true, ['.next'] = true, ['.turbo'] = true }

---@param build_dir string
---@param cand string relative path from some package root
---@param max_depth integer
---@return string|nil absolute path if exactly one match is found
local function search_monorepo(build_dir, cand, max_depth)
  local found
  local function walk(dir, depth)
    if found ~= nil or depth > max_depth then
      return
    end
    local handle = vim.loop.fs_scandir(dir)
    if not handle then
      return
    end
    while true do
      local n, t = vim.loop.fs_scandir_next(handle)
      if not n then
        break
      end
      if t == 'directory' and not ignore_dirs[n] and n:sub(1, 1) ~= '.' then
        local sub = dir .. '/' .. n
        local candidate = sub .. '/' .. cand
        if vim.fn.filereadable(candidate) == 1 then
          if found then
            found = false -- ambiguous: more than one match, give up
            return
          end
          found = candidate
        end
        walk(sub, depth + 1)
      end
    end
  end
  walk(build_dir, 1)
  return found or nil
end

--- find the real path for a filename that efm captured with a runner prefix
--- (e.g. turbo's "@scope/pkg:task: src/foo.ts"). tries progressive strips of
--- "<prefix>: " chunks, resolving each candidate against build_dir directly
--- and then searching its subdirectories (common monorepo package layout)
---@param name string filename as stored on the qf item's buffer
---@param build_dir string directory the build ran in
---@return string|nil absolute path if a real file is found
local function resolve_real_path(name, build_dir)
  local function try(p)
    if p == '' then
      return nil
    end
    if p:sub(1, 1) ~= '/' then
      p = build_dir .. '/' .. p
    end
    return vim.fn.filereadable(p) == 1 and p or nil
  end

  local candidates = { name }
  local current = name
  while true do
    local rest = current:match '^.-:%s+(.+)$'
    if not rest or rest == current then
      break
    end
    current = rest
    table.insert(candidates, current)
  end

  for _, cand in ipairs(candidates) do
    local direct = try(cand)
    if direct then
      return direct
    end
    if cand:sub(1, 1) ~= '/' then
      local found = search_monorepo(build_dir, cand, 3)
      if found then
        return found
      end
    end
  end

  -- `setqflist({lines=...})` resolves relative filenames against nvim's cwd, not
  -- build_dir, so a build run in a subdirectory yields absolute paths missing that
  -- subdirectory. strip the nvim cwd prefix and re-resolve against build_dir
  local nvim_cwd = vim.fn.getcwd() .. '/'
  for _, cand in ipairs(candidates) do
    if cand:sub(1, #nvim_cwd) == nvim_cwd then
      local rel = cand:sub(#nvim_cwd + 1)
      local direct = try(rel)
      if direct then
        return direct
      end
      local found = search_monorepo(build_dir, rel, 3)
      if found then
        return found
      end
    end
  end

  return nil
end

--- repair qf items whose filenames were polluted by task-runner prefixes.
--- memoizes per unique source name so a repeated prefix is stat'd once
---@param items table[]
---@param build_dir string
---@return table[] items with repaired bufnrs (unresolvable entries marked invalid)
local function repair_qf_paths(items, build_dir)
  local cache = {}
  for _, item in ipairs(items) do
    if item.valid == 1 and item.bufnr and item.bufnr > 0 then
      local name = vim.api.nvim_buf_get_name(item.bufnr)
      if name ~= '' and vim.fn.filereadable(name) ~= 1 then
        local fixed = cache[name]
        if fixed == nil then
          fixed = resolve_real_path(name, build_dir) or false
          cache[name] = fixed
        end
        if fixed then
          item.bufnr = vim.fn.bufadd(fixed)
        else
          item.valid = 0
          item.bufnr = 0 -- prevent navigation to the wrong empty buffer
        end
      end
    end
  end
  return items
end

--- a repeat of an earlier diagnostic stays in the log as text, so `]q` skips it
---@param items table[]
---@param seen table<string, true> keys of the build's diagnostics so far
local function demote_duplicates(items, seen)
  for _, item in ipairs(items) do
    if item.valid == 1 then
      local key = table.concat({
        vim.api.nvim_buf_get_name(item.bufnr),
        item.lnum or 0,
        item.end_lnum or 0,
        item.col or 0,
        item.end_col or 0,
        item.type or '',
        item.nr or '',
        item.text or '',
      }, ':')
      if seen[key] then
        item.valid = 0
      end
      seen[key] = true
    end
  end
end

--- `vim.g.build_cmd_prefix`, set per project from an exrc `.nvim.lua`, runs
--- every build through another command, e.g.
--- `{ 'docker', 'exec', '-w', '{dir}', 'ctr' }`; `{dir}` is the build dir
---@param cmd string[]
---@param build_dir string
---@return string[]
local function with_cmd_prefix(cmd, build_dir)
  local prefix = vim.g.build_cmd_prefix
  if type(prefix) ~= 'table' then
    return cmd
  end
  local full = {}
  for _, arg in ipairs(prefix) do
    table.insert(full, arg == '{dir}' and build_dir or arg)
  end
  return vim.list_extend(full, cmd)
end

---@return boolean
local function current_list_is_build()
  return vim.fn.getqflist({ title = 0 }).title:find '^Run:' ~= nil
end

-- each build list's lines as the build printed them, by list id, shown in
-- place of quickfix's `file|lnum| text` layout. after/syntax/qf.lua
-- highlights them
---@type table<integer, string[]>
local printed_lines = {}

--- `quickfixtextfunc` of build lists
---@param info { id: integer, start_idx: integer, end_idx: integer }
---@return string[]
function M.quickfix_text(info)
  local lines = printed_lines[info.id]
  -- the function stays on a list another feature replaces in place (a scan's
  -- setqflist 'r'), so it checks the list is still this build's log. an empty
  -- result gives quickfix's default `file|lnum| text` layout
  local list = vim.fn.getqflist { id = info.id, title = 0, size = 0 }
  if not lines or #lines ~= list.size or not list.title:find '^Run:' then
    printed_lines[info.id] = nil
    return {}
  end
  local shown = vim.list_slice(lines, info.start_idx, info.end_idx)
  for i, line in ipairs(shown) do
    -- an empty string gets quickfix's default layout for that entry
    if line == '' then
      shown[i] = ' '
    end
  end
  return shown
end

--- replaces a previous build list in place, otherwise pushes a new list so
--- the current one stays reachable with :colder
---@param title string
---@param header string[]
---@return integer id
local function create_build_list(title, header)
  local action = current_list_is_build() and 'r' or ' '
  vim.fn.setqflist({}, action, {
    title = title,
    items = {},
    quickfixtextfunc = "v:lua.require'features.build'.quickfix_text",
  })
  local id = vim.fn.getqflist({ id = 0 }).id
  -- stored before the header goes in: an open qf window draws it straight away
  printed_lines[id] = vim.list_extend({}, header)
  local items = vim.tbl_map(function(line)
    return { text = line, valid = 0 }
  end, header)
  vim.fn.setqflist({}, 'a', { id = id, items = items })
  return id
end

---@param id integer
---@return boolean
local function list_is_current(id)
  return vim.fn.getqflist({ id = 0 }).id == id
end

---@return integer|nil
local function qf_window()
  for _, info in ipairs(vim.fn.getwininfo()) do
    if info.quickfix == 1 and info.loclist == 0 then
      return info.winid
    end
  end
  return nil
end

--- opens the quickfix window at the bottom, leaving focus where it was
local function open_qf_window()
  local prev = vim.api.nvim_get_current_win()
  vim.cmd 'botright copen'
  if vim.api.nvim_win_is_valid(prev) then
    vim.api.nvim_set_current_win(prev)
  end
end

---@class BuildJob
---@field obj vim.SystemObj|nil
---@field cancelled boolean
---@field qf_id integer
---@field seen table<string, true> for demote_duplicates
---@field valid_count integer its diagnostics, counted before path repair
---@field warning_count integer the warnings among them
---@field opened boolean whether the qf window has been opened for it
---@field show_output boolean opens the qf window on a clean finish too
---@field started number `vim.uv.hrtime()` at start
---@field unterminated boolean the last line printed so far had no newline
---@field printed boolean the build has printed a line

---@type BuildJob|nil
local current

-- a build still running after this opens the qf window, as does its first
-- diagnostic
local OPEN_DELAY_MS = 1000

--- the build runs detached, as a process group leader, so the signal also
--- reaches the tools it spawned (make's recipe shells), which hold its pipes
---@param job BuildJob
local function kill_build(job)
  if job.obj and job.obj.pid then
    vim.uv.kill(-job.obj.pid, 'sigterm')
  end
end

function M.cancel()
  if not current then
    return
  end
  current.cancelled = true
  kill_build(current)
end

-- an unterminated line this long is flushed as it stands
local MAX_PARTIAL = 64 * 1024

--- splits stream chunks into whole lines. runs in a luv callback,
--- so it only does string work
---@param on_lines fun(lines: string[], unterminated: boolean)
---@return fun(err: string?, data: string?)
local function line_reader(on_lines)
  local partial = ''
  return function(_, data)
    local text
    local unterminated = not data
    if not data then
      if partial == '' then
        return
      end
      text, partial = partial, ''
    else
      -- partial never holds a newline, so only the new chunk is searched
      local last_nl = data:find '\n[^\n]*$'
      if last_nl then
        text = partial .. data:sub(1, last_nl - 1)
        partial = data:sub(last_nl + 1)
      else
        partial = partial .. data
        if #partial < MAX_PARTIAL then
          return
        end
        text, partial = partial, ''
      end
    end
    local lines = {}
    for line in (text .. '\n'):gmatch '(.-)\n' do
      -- a progress bar redraws over itself with `\r`; a terminal shows the last draw
      line = strip_ansi(line):match '([^\r]*)\r*$'
      -- a lua string with a NUL crosses into vimscript as a Blob, which setqflist rejects
      line = line:gsub('%z', '^@')
      table.insert(lines, line)
    end
    on_lines(lines, unterminated)
  end
end

--- a line efm parses as a diagnostic becomes that item, any other line a text item
---@param line string
---@param efm string
---@return table
local function line_to_item(line, efm)
  local parsed = vim.fn.getqflist({ lines = { line }, efm = efm }).items[1]
  if parsed and parsed.valid == 1 then
    return parsed
  end
  return { text = line, valid = 0 }
end

---@param job BuildJob
local function open_window(job)
  if job ~= current or job.opened or not list_is_current(job.qf_id) then
    return
  end
  job.opened = true
  open_qf_window()
  local win = vim.fn.getqflist({ winid = 0 }).winid
  if win ~= 0 then
    vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win)), 0 })
  end
end

--- appends to the build list; a qf window whose cursor is on the last line
--- follows the new ones
---@param job BuildJob
---@param lines string[]
---@param items table[]
local function append_to_list(job, lines, items)
  if vim.fn.getqflist({ id = job.qf_id }).id ~= job.qf_id then
    return
  end
  local win = list_is_current(job.qf_id) and qf_window() or nil
  local follow = false
  if win then
    local buf = vim.api.nvim_win_get_buf(win)
    follow = vim.api.nvim_win_get_cursor(win)[1] == vim.api.nvim_buf_line_count(buf)
  end
  vim.list_extend(printed_lines[job.qf_id], lines)
  vim.fn.setqflist({}, 'a', { id = job.qf_id, items = items })
  if follow and win then
    vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win)), 0 })
  end
end

local TIME_FORMAT = '%a %b %d %H:%M:%S'

--- `run <outcome> at <time>, duration <s>`, after a blank line when the
--- output ended with a newline, as emacs's compilation buffer does. with no
--- output, the header's blank line is the separator
---@param job BuildJob
---@param outcome string
local function append_footer(job, outcome)
  local seconds = (vim.uv.hrtime() - job.started) / 1e9
  local footer = string.format('run %s at %s, duration %.2f s', outcome, os.date(TIME_FORMAT), seconds)
  local lines = { '', footer }
  if job.unterminated or not job.printed then
    lines = { footer }
  end
  local items = vim.tbl_map(function(line)
    return { text = line, valid = 0 }
  end, lines)
  append_to_list(job, lines, items)
end

---@param job BuildJob
---@param cfg table
---@param build_dir string
---@param lines string[]
---@param unterminated boolean the last line had no newline
local function add_lines(job, cfg, build_dir, lines, unterminated)
  local items = {}
  for _, line in ipairs(lines) do
    table.insert(items, line_to_item(line, cfg.efm))
  end
  job.unterminated = unterminated
  job.printed = true
  demote_duplicates(items, job.seen)
  -- a frame in a library (zig's std, node_modules) stays `<CR>`-able but out
  -- of `]q` and the counts, so a test failure's trace leads to your own code.
  -- relative paths resolve inside cwd here, before repair, so only absolute
  -- ones outside it are caught
  for _, item in ipairs(items) do
    if item.valid == 1 and scan_runner.in_library(item) then
      item.valid = 0
    end
  end
  local found = 0
  for _, item in ipairs(items) do
    if item.valid == 1 then
      found = found + 1
      if item.type == 'w' or item.type == 'W' then
        job.warning_count = job.warning_count + 1
      end
    end
  end
  job.valid_count = job.valid_count + found
  append_to_list(job, lines, repair_qf_paths(items, build_dir))
  if found > 0 then
    open_window(job)
  end
end

---@param job BuildJob
---@param cmd_str string
---@param result vim.SystemCompleted
local function finish_build(job, cmd_str, result)
  local succeeded = result.code == 0
  append_footer(job, succeeded and 'finished' or ('exited with code ' .. result.code))

  -- a clean run leaves the qf window as it was: open if it streamed there,
  -- closed if the run finished before the window opened
  if succeeded and job.valid_count == 0 then
    vim.notify('Succeeded: ' .. cmd_str, vim.log.levels.INFO, { title = 'Run', timeout = 3000 })
    if job.show_output and not job.opened and list_is_current(job.qf_id) then
      open_qf_window()
    end
    return
  end

  local nr = vim.fn.getqflist({ id = job.qf_id, nr = 0 }).nr

  if succeeded then
    vim.notify('Succeeded, ' .. job.valid_count .. ' warning(s): ' .. cmd_str, vim.log.levels.WARN, { title = 'Run', timeout = 3000 })
  elseif job.valid_count > 0 then
    local counts = (job.valid_count - job.warning_count) .. ' error(s)'
    if job.warning_count > 0 then
      counts = counts .. ', ' .. job.warning_count .. ' warning(s)'
    end
    vim.notify('Failed, ' .. counts .. ': ' .. cmd_str, vim.log.levels.ERROR, { title = 'Run', timeout = 3000 })
  else
    vim.notify('Failed (exit ' .. result.code .. '): ' .. cmd_str, vim.log.levels.ERROR, { title = 'Run', timeout = 3000 })
  end
  if nr > 0 then
    vim.cmd('silent ' .. nr .. 'chistory')
    open_qf_window()
  end
end

--- a build started while another runs kills the running one
---@param cfg table Build config with cmd, optional efm, optional label
---for display in place of the cmd, and optional show_output
local function run_build(cfg)
  local cmd_str = cfg.label or format_cmd_for_display(cfg.cmd)
  local build_dir = cfg.build_dir or vim.fn.getcwd()
  -- getcwd() is '' once the cwd is deleted, e.g. a project re-scaffolded under nvim
  if build_dir == '' or vim.fn.isdirectory(build_dir) == 0 then
    vim.notify('Build directory no longer exists, :cd back into the project', vim.log.levels.ERROR, { title = 'Run' })
    return
  end

  if current then
    kill_build(current)
    vim.notify('Restarted: ' .. cmd_str, vim.log.levels.INFO, { title = 'Run', timeout = 3000 })
  end

  ---@type BuildJob
  local job = {
    cancelled = false,
    seen = {},
    valid_count = 0,
    warning_count = 0,
    opened = false,
    show_output = cfg.show_output == true,
    qf_id = 0,
    started = vim.uv.hrtime(),
    unterminated = false,
    printed = false,
  }

  local function on_lines(lines, unterminated)
    vim.schedule(function()
      if job == current then
        add_lines(job, cfg, build_dir, lines, unterminated)
      end
    end)
  end

  local progress = start_build_progress(cmd_str)
  job.obj = vim.system(
    with_cmd_prefix(cfg.cmd, build_dir),
    {
      cwd = build_dir,
      detach = true,
      stdout = line_reader(on_lines),
      stderr = line_reader(on_lines),
    },
    vim.schedule_wrap(function(result)
      if progress then
        progress:finish()
      end
      if job ~= current then
        return
      end
      current = nil
      if job.cancelled then
        append_footer(job, 'cancelled')
        vim.notify('Cancelled: ' .. cmd_str, vim.log.levels.WARN, { title = 'Run', timeout = 3000 })
        return
      end
      finish_build(job, cmd_str, result)
    end)
  )
  current = job
  job.qf_id = create_build_list('Run: ' .. cmd_str, { 'run started at ' .. os.date(TIME_FORMAT), cmd_str, '' })
  vim.defer_fn(function()
    open_window(job)
  end, OPEN_DELAY_MS)
  -- a detached build outlives nvim otherwise
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = vim.api.nvim_create_augroup('BuildJob', { clear = true }),
    callback = function()
      if current then
        kill_build(current)
      end
    end,
  })
end

-- gcc, clang and zig cc diagnostics, typed. ahead of go's untyped
-- `%f:%l:%c: %m`, which matches the same lines
local CC_EFM = '%f:%l:%c: %trror: %m,%f:%l:%c: %tarning: %m,%-G%f:%l:%c: note: %m'

--- efm for Makefile targets, where the underlying tool is unknown: CC_EFM, then
--- every build_configs efm in order, with each catch-all ignore (%-G%.%#)
--- replaced by one at the end so an earlier config can't swallow a later
--- config's lines
---@return string combined errorformat
local function combined_efm()
  local parts = { CC_EFM }
  for _, cfg in ipairs(build_configs) do
    local efm = cfg.efm:gsub(',?%%%-G%%.%%#', '')
    if efm ~= '' then
      table.insert(parts, efm)
    end
  end
  table.insert(parts, '%-G%.%#')
  return table.concat(parts, ',')
end

-- the last command typed into :Run, keyed by cwd. older ones are in the
-- cmdline history (`:Run zig<Up>`). the run picker's history stores display
-- labels, which drop path arguments
local HISTORY_PATH = vim.fn.stdpath 'state' .. '/build-history.json'

---@return table<string, string>
local function read_history()
  local fh = io.open(HISTORY_PATH, 'r')
  if not fh then
    return {}
  end
  local ok, data = pcall(vim.json.decode, fh:read '*a')
  fh:close()
  if not ok or type(data) ~= 'table' then
    return {}
  end
  return data
end

---@return string|nil
local function last_typed_command()
  local cmd = read_history()[vim.fn.getcwd()]
  if type(cmd) ~= 'string' then
    return nil
  end
  return cmd
end

---@param cmd string
local function record_command(cmd)
  local history = read_history()
  history[vim.fn.getcwd()] = cmd
  local fh = io.open(HISTORY_PATH, 'w')
  if fh then
    fh:write(vim.json.encode(history))
    fh:close()
  end
end

---@param cmd string[]
---@return string
local function shell_join(cmd)
  return table.concat(
    vim.tbl_map(function(arg)
      return arg:match '^[%w%-_./=:@+,]+$' and arg or vim.fn.shellescape(arg)
    end, cmd),
    ' '
  )
end

--- the last build however it was started (:Run or the picker): the bare
--- `:Run` prompt's default, and in cmdline history for `:Run <Up>`
---@param cmd string
local function remember_command(cmd)
  record_command(cmd)
  vim.fn.histadd('cmd', 'Run ' .. cmd)
end

--- a picked build as a command line to run from cwd, with a `cd` when it
--- builds in a subdirectory
---@param cfg table
---@return string
local function command_line(cfg)
  local cmd = shell_join(cfg.cmd)
  local cwd = vim.fn.getcwd()
  if not cfg.build_dir or cfg.build_dir == cwd then
    return cmd
  end
  return 'cd ' .. shell_join { vim.fn.fnamemodify(cfg.build_dir, ':.') } .. ' && ' .. cmd
end

--- runs through `sh -c` so quotes, globs, `&&` and `VAR=x` prefixes work.
--- sh rather than 'shell' because a build_cmd_prefix container may lack zsh
---@param cmd string
---@return RunEntry
local function typed_entry(cmd)
  -- a typed command is run for its output, so a clean finish still shows it
  local cfg = { cmd = { 'sh', '-c', cmd }, label = cmd, efm = combined_efm(), build_dir = vim.fn.getcwd(), show_output = true }
  return {
    name = 'run: ' .. cmd,
    run = function()
      remember_command(cmd)
      run_build(cfg)
    end,
  }
end

--- the running build's cancel entry, the detected build, build-like Makefile
--- targets and package scripts, then the last command typed into :Run, for the
--- features/run.lua picker. duplicate commands keep their first entry
---@return RunEntry[]
function M.entries()
  local entries = {}
  local seen = {}
  local function add(cfg)
    local label = cfg.label or format_cmd_for_display(cfg.cmd)
    if seen[label] then
      return
    end
    seen[label] = true
    table.insert(entries, {
      name = 'build: ' .. label,
      run = function()
        remember_command(command_line(cfg))
        run_build(cfg)
      end,
    })
  end

  if current then
    table.insert(entries, { name = 'run: cancel', untracked = true, run = M.cancel })
  end

  local cfg = detect_build()
  if cfg then
    add(cfg)
  end

  local efm = combined_efm()
  local make_dir, makefile_path = nearest_makefile()
  if make_dir then
    for _, target in ipairs(parse_make_build_targets(makefile_path)) do
      add { cmd = { 'make', target }, efm = efm, build_dir = make_dir }
    end
  end

  local dir, scripts = package_scripts()
  if dir then
    local runner = detect_pkg_runner(dir)
    for _, script in ipairs(scripts) do
      add { cmd = { runner, 'run', script }, efm = efm, build_dir = dir }
    end
  end

  local typed = last_typed_command()
  if typed and not seen[typed] then
    table.insert(entries, typed_entry(typed))
  end

  return entries
end

--- `:Run {cmd}` (or `:R`) runs any command into the quickfix log. bare `:Run`
--- prompts, pre-filled with the last command or the detected build
function M.setup()
  local function run(cmd)
    cmd = vim.trim(cmd)
    if cmd ~= '' then
      require('features.run').run(typed_entry(cmd))
    end
  end

  local function run_command(opts)
    if opts.args ~= '' then
      run(opts.args)
      return
    end
    local detected = detect_build()
    local default = last_typed_command() or (detected and shell_join(detected.cmd)) or ''
    vim.ui.input({ prompt = 'Run: ', default = default }, function(input)
      if input then
        run(input)
      end
    end)
  end

  local opts = { nargs = '*', complete = 'shellcmdline', desc = 'Run a command into the quickfix log' }
  vim.api.nvim_create_user_command('Run', run_command, opts)
  vim.api.nvim_create_user_command('R', run_command, opts)
end

return M
