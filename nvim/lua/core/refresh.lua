-- refresh workflows: a fresh nvim via :restart!, and a lighter refresh for
-- treesitter + semantic tokens

local M = {}

local function refresh_treesitter()
  local bufnr = vim.api.nvim_get_current_buf()
  local ft = vim.bo[bufnr].filetype
  local lang = vim.treesitter.language.get_lang(ft) or ft

  if lang ~= '' and not pcall(vim.treesitter.language.inspect, lang) then
    vim.notify('Missing tree-sitter parser for ' .. lang .. '. Run :TSInstall ' .. lang, vim.log.levels.WARN)
    return
  end

  local ok, parser = pcall(vim.treesitter.get_parser, bufnr)
  if ok and parser then
    parser:parse(true)
  end

  if vim.lsp.semantic_tokens then
    vim.lsp.semantic_tokens.force_refresh(bufnr)
  end

  vim.notify('Refreshed tree-sitter', vim.log.levels.INFO)
end

-- the buffer the dashboard toggle replaced, restored on the next toggle
local dashboard_prev_buf = nil

local function toggle_dashboard()
  if vim.bo.filetype == 'snacks_dashboard' then
    local target = dashboard_prev_buf
    if not (target and vim.api.nvim_buf_is_valid(target)) then
      local alt = vim.fn.bufnr '#'
      target = alt > 0 and vim.api.nvim_buf_is_valid(alt) and alt or nil
    end
    if target then
      vim.api.nvim_set_current_buf(target)
    end
    dashboard_prev_buf = nil
    return
  end

  dashboard_prev_buf = vim.api.nvim_get_current_buf()
  ---@diagnostic disable-next-line: missing-fields
  Snacks.dashboard.open { win = vim.api.nvim_get_current_win() }
end

function M.setup()
  vim.keymap.set('n', '<leader>lR', '<cmd>restart!<CR>', { desc = '[R]estart Neovim (fresh, no session)' })
  vim.keymap.set('n', '<leader>lt', refresh_treesitter, { desc = 'Refresh [T]reesitter' })
  vim.keymap.set('n', '<leader>wd', toggle_dashboard, { desc = '[D]ashboard (toggle in current window)' })
end

return M
