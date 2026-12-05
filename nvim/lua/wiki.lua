-- wiki-link resolver for markdown `gf`.
-- turns `[[name]]`, `[[name|alias]]`, or `[[name#anchor]]` into an absolute
-- path. used by after/ftplugin/markdown.lua via 'includeexpr'.

local M = {}

local function clean(name)
  return (name:gsub('[%[%]]', ''):gsub('|.*$', ''):gsub('#.*$', ''))
end

-- `-`/`_` are interchangeable and claude's memory type prefixes are optional
local function norm(fname)
  return (fname:lower():gsub('-', '_'))
end

local function slug(fname)
  return (norm(fname):gsub('^feedback_', ''):gsub('^project_', ''):gsub('^reference_', ''):gsub('^user_', ''))
end

-- returns a single path, or nil plus the loose candidates when several match.
-- order: sibling, exact name under the repo root, `-`/`_` respelling, then
-- prefix-insensitive match
local function lookup(cleaned)
  local buf_dir = vim.fn.expand '%:p:h'
  local file = cleaned:match '%.md$' and cleaned or cleaned .. '.md'
  local root = vim.fs.root(buf_dir, { '.git' }) or buf_dir

  local sibling = buf_dir .. '/' .. file
  if vim.fn.filereadable(sibling) == 1 then
    return sibling
  end

  local exact = vim.fs.find(file, { path = root, type = 'file', limit = 1 })
  if exact[1] then
    return exact[1]
  end

  local spelled = vim.fs.find(function(fname)
    return norm(fname) == norm(file)
  end, { path = root, type = 'file', limit = 1 })
  if spelled[1] then
    return spelled[1]
  end

  local want = slug(file)
  local loose = vim.fs.find(function(fname)
    return slug(fname) == want
  end, { path = root, type = 'file', limit = math.huge })
  if #loose == 1 then
    return loose[1]
  end
  return nil, loose
end

-- 'includeexpr' entry point; falls back to the cleaned name so vim's own
-- path/suffixesadd lookup can try
function M.resolve(name)
  local cleaned = clean(name)
  if cleaned == '' then
    return name
  end
  local path, candidates = lookup(cleaned)
  if path then
    return path
  end
  if #candidates > 1 then
    vim.notify('wiki: ambiguous link ' .. cleaned .. '\n' .. table.concat(candidates, '\n'), vim.log.levels.WARN)
  end
  return cleaned
end

local function link_target(line, col)
  for s, target, e in line:gmatch '()%[%[(.-)%]%]()' do
    if col >= s and col < e then
      return target
    end
  end
  for s, target, e in line:gmatch '()%[[^%]]*%]%(([^)]*)%)()' do
    if col >= s and col < e then
      return target
    end
  end
end

local function pick(cleaned, candidates)
  local pickers = require 'telescope.pickers'
  local finders = require 'telescope.finders'
  local make_entry = require 'telescope.make_entry'
  local actions = require 'telescope.actions'
  local action_state = require 'telescope.actions.state'
  local values = require('telescope.config').values
  pickers
    .new({}, {
      prompt_title = 'Link: ' .. cleaned,
      finder = finders.new_table { results = candidates, entry_maker = make_entry.gen_from_file {} },
      sorter = values.file_sorter {},
      previewer = values.file_previewer {},
      attach_mappings = function(bufnr)
        actions.select_default:replace(function()
          local entry = action_state.get_selected_entry()
          actions.close(bufnr)
          if entry then
            vim.cmd.edit(vim.fn.fnameescape(entry.path or entry[1]))
          end
        end)
        return true
      end,
    })
    :find()
end

-- `gf` on a `[[wiki]]` or `[text](target)` link anywhere inside it; plain `gf` elsewhere
function M.follow()
  local line = vim.api.nvim_get_current_line()
  local target = link_target(line, vim.api.nvim_win_get_cursor(0)[2] + 1)
  if not target or target:match '^%a[%w+.-]*:' then
    vim.cmd.normal { 'gf', bang = true }
    return
  end
  local cleaned = clean(target)
  local path, candidates = lookup(cleaned)
  if path then
    vim.cmd.edit(vim.fn.fnameescape(path))
  elseif #candidates > 1 then
    pick(cleaned, candidates)
  else
    vim.notify('wiki: no file for ' .. target, vim.log.levels.ERROR)
  end
end

return M
