-- keeps a session file per instance and reports `nvim -S <file>` to the
-- terminal (OSC 7577), so a rex server restart brings the editor back. the
-- matching trust rule is `resume.trust.nvim` in rex/init.lua

local M = {}

local dir = vim.fn.stdpath 'state' .. '/rex-sessions'
-- a file is only read when rex resumes it after a server restart; past this
-- age with its owner gone, the block it belonged to was closed
local max_age = 7 * 24 * 60 * 60

local token
local owner
local file
local save_timer

local function send(fields)
  local body = ('pid=%d:time=%d:%s'):format(owner, os.time(), fields)
  local mac = vim.fn.sha256(body .. ':' .. token)
  vim.api.nvim_ui_send(('\27]7577;%s:mac=%s\27\\'):format(body, mac))
end

local function report()
  local argv = {}
  for i, arg in ipairs { 'nvim', '-S', file } do
    argv[i] = vim.base64.encode(arg)
  end
  send('argv=' .. table.concat(argv, ','))
end

local function save()
  local sessionoptions = vim.o.sessionoptions
  vim.o.sessionoptions = 'buffers,curdir,help,tabpages,winsize'
  local this_session = vim.v.this_session
  pcall(vim.cmd.mksession, { vim.fn.fnameescape(file), bang = true })
  vim.v.this_session = this_session
  vim.o.sessionoptions = sessionoptions
end

---@param pid integer?
local function running(pid)
  if not pid then
    return false
  end
  local _, _, err = vim.uv.kill(pid, 0)
  return err ~= 'ESRCH'
end

local function prune()
  local now = os.time()
  for name, kind in vim.fs.dir(dir) do
    local path = dir .. '/' .. name
    local stat = vim.uv.fs_stat(path)
    if kind == 'file' and stat and now - stat.mtime.sec > max_age and not running(tonumber(name:match '^(%d+)%.vim$')) then
      os.remove(path)
    end
  end
end

-- mksession can't save the dashboard's buffer, so its tab loads as an empty one
local function reopen_dashboard()
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local wins = vim.tbl_filter(function(win)
      return vim.api.nvim_win_get_config(win).relative == ''
    end, vim.api.nvim_tabpage_list_wins(tab))
    local buf = vim.api.nvim_win_get_buf(wins[1])
    local empty = vim.api.nvim_buf_line_count(buf) == 1 and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ''
    if #wins == 1 and empty and vim.api.nvim_buf_get_name(buf) == '' and vim.bo[buf].buftype == '' then
      ---@diagnostic disable-next-line: missing-fields
      Snacks.dashboard.open { win = wins[1] }
    end
  end
end

local function start()
  vim.fn.mkdir(dir, 'p', '0700')
  prune()

  -- a resumed instance loaded the previous instance's file through -S
  local loaded = vim.v.this_session
  local resumed = loaded ~= '' and vim.fs.dirname(loaded) == dir
  if resumed then
    reopen_dashboard()
  end
  file = ('%s/%d.vim'):format(dir, owner)
  save()
  if resumed and loaded ~= file then
    os.remove(loaded)
  end
  report()

  save_timer = vim.uv.new_timer()
  local group = vim.api.nvim_create_augroup('rex-resume', { clear = true })
  vim.api.nvim_create_autocmd({
    'BufEnter',
    'BufDelete',
    'WinNew',
    'WinClosed',
    'TabNew',
    'TabClosed',
    'DirChanged',
    'VimResized',
    'FocusLost',
  }, {
    group = group,
    callback = function()
      save_timer:start(500, 0, vim.schedule_wrap(save))
    end,
  })
  vim.api.nvim_create_autocmd('VimResume', { group = group, callback = report })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function()
      save_timer:stop()
      -- a hangup reaches the TUI, and the server then exits with no UI left: the
      -- terminal ending, which is when the record is needed
      if vim.v.dying ~= 0 or #vim.api.nvim_list_uis() == 0 then
        return
      end
      send 'clear=1'
      os.remove(file)
    end,
  })
end

function M.setup()
  token = vim.env.OSC7577_TOKEN
  if not token then
    return
  end
  -- :terminal and job children would otherwise report over this instance
  vim.env.OSC7577_TOKEN = nil

  vim.api.nvim_create_autocmd('UIEnter', {
    once = true,
    callback = function()
      local tty_ui = vim.iter(vim.api.nvim_list_uis()):any(function(ui)
        return ui.stdout_tty
      end)
      if not tty_ui then
        return
      end
      -- this process is the server; the terminal runs its parent, the TUI
      owner = vim.uv.os_getppid()
      vim.schedule(start)
    end,
  })
end

return M
