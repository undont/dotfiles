-- basic editing keymaps, plus setup() of the modules that own the rest

local M = {}

local function git_root()
  local buf = vim.api.nvim_buf_get_name(0)
  return vim.fs.root(buf ~= '' and buf or vim.fn.getcwd(), '.git')
end

-- differ's buffer-name layout is internal to differ, not API:
-- differ://[old/|new/|merge/<side>/]<repo-relative path>[#<bufnr>]
local differ_views = { panel = true, history = true, overview = true, blank = true }

---@param name string buffer name after `differ://`
---@return string?
local function differ_file_path(name)
  local rel = name:gsub('#%d+$', '')
  if differ_views[rel] then
    return nil
  end
  rel = rel:match '^merge/[^/]+/(.+)$' or rel:match '^old/(.+)$' or rel:match '^new/(.+)$' or rel
  local cwd = vim.fn.getcwd()
  return vim.fs.joinpath(vim.fs.root(cwd, '.git') or cwd, rel)
end

---@return string?
local function buffer_file_path()
  local path = vim.fn.expand '%:p'
  local differ = path:match '^differ://(.*)$'
  if differ then
    return differ_file_path(differ)
  end
  -- oil:// and similar schemes wrap an absolute path
  return path:match '://(.*)' or path
end

-- native multicursor keeps its cursors as extmarks in this namespace
local multicursor_ns = vim.api.nvim_create_namespace 'nvim.multicursor'

local function clear_multicursors_or_highlight()
  if #vim.api.nvim_buf_get_extmarks(0, multicursor_ns, 0, -1, { limit = 1 }) > 0 then
    vim.api.nvim_buf_clear_namespace(0, multicursor_ns, 0, -1)
    return
  end
  vim.cmd.nohlsearch()
end

function M.setup()
  -- stands in for the default <C-l> multicursor clear, since <C-l> is window nav here
  vim.keymap.set('n', '<Esc>', clear_multicursors_or_highlight, { desc = 'Clear multicursors, else search highlight' })

  -- `unnamedplus` routes deletes through + too; "0 only holds the last yank
  vim.keymap.set({ 'n', 'x' }, '<leader>v', '"0p', { desc = 'Paste last yank' })
  vim.keymap.set({ 'n', 'x' }, '<leader>V', '"0P', { desc = 'Paste last yank (above)' })

  -- i/a on an empty line reindent via cc, which respects indentexpr
  local function smart_insert(fallback)
    return function()
      return #vim.api.nvim_get_current_line() == 0 and '"_cc' or fallback
    end
  end
  vim.keymap.set('n', 'i', smart_insert 'i', { expr = true, desc = 'Insert (smart indent on empty line)' })
  vim.keymap.set('n', 'a', smart_insert 'a', { expr = true, desc = 'Append (smart indent on empty line)' })

  -- m/M take over line ends, so gm sets marks
  vim.keymap.set({ 'n', 'x', 'o' }, 'm', '^', { desc = 'First non-blank character' })
  vim.keymap.set({ 'n', 'x', 'o' }, 'M', '$', { desc = 'End of line' })
  vim.keymap.set('n', 'gm', 'm', { desc = 'Set mark' })

  -- a count would jump to that buffer number, including ui2's hidden scratch buffers
  vim.keymap.set('n', '<C-^>', '<Cmd>exe "normal! \\<C-^>"<CR>', { desc = 'Alternate file (ignores count)' })

  vim.keymap.set('n', '<leader>i', 'i<Space><Esc>', { desc = '[I]nsert space' })

  vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

  -- wrapper chars (<>, (), [], quotes) come through when the treesitter
  -- highlighter is inactive or the <cfile> fallback is used
  vim.keymap.set('n', 'gx', function()
    local urls = require('vim.ui')._get_urls()
    for _, url in ipairs(urls) do
      local cleaned = url:gsub('^[%<%(%[%"\']+', ''):gsub('[%>%)%]%"\']+$', '')
      vim.ui.open(cleaned)
    end
  end, { desc = 'Open URL/file under cursor (strip wrappers)' })

  vim.keymap.set('n', '<leader>by', function()
    local path = buffer_file_path()
    if not path then
      vim.notify('no file path for this buffer', vim.log.levels.WARN)
      return
    end
    vim.fn.setreg('+', path)
    vim.notify(path, vim.log.levels.INFO)
  end, { desc = '[Y]ank file path' })

  vim.keymap.set('n', '<leader>g', function()
    if not git_root() and not (vim.env.GIT_DIR and vim.env.GIT_WORK_TREE) then
      vim.notify('not in a git repository', vim.log.levels.WARN)
      return
    end
    vim.cmd 'LazyGit'
  end, { desc = 'Lazy[G]it' })

  vim.keymap.set('n', '<leader>u', function()
    vim.cmd 'packadd nvim.undotree'
    require('undotree').open { command = '60vnew' }
  end, { desc = '[U]ndo tree' })

  require('core.folding').setup()
  require('core.windows').setup()
  require('core.macos-nav').setup()
  require('core.refresh').setup()
  require('core.spellcheck').setup()
end

return M
