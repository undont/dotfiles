-- window navigation, zoom, and resize keymaps

local M = {}

-- native multicursor (nvim 0.13) keeps its cursors as extmarks in this
-- namespace and clears them from the default <C-l> map, which is window nav here
local mc_ns = vim.api.nvim_create_namespace 'nvim.multicursor'

local function clear_multicursors()
  if #vim.api.nvim_buf_get_extmarks(0, mc_ns, 0, -1, { limit = 1 }) == 0 then
    return false
  end
  vim.api.nvim_buf_clear_namespace(0, mc_ns, 0, -1)
  return true
end

-- with cmdheight=0, a height resize on a window with no vertical neighbour
-- grows the command line and shows the last ':' command again
local function resize_height(cmd)
  return function()
    if vim.fn.winnr 'j' ~= vim.fn.winnr() or vim.fn.winnr 'k' ~= vim.fn.winnr() then
      vim.cmd(cmd)
    end
  end
end

--- closes the zoom tab and returns to the tab it was opened from. after/ftplugin/qf.lua
--- calls it so `<CR>` in a zoomed qf list jumps in the original layout
---@return boolean false when the current tab isn't a zoom tab
function M.unzoom()
  if not vim.t.zoomed then
    return false
  end
  -- closing the tab discards its `zoomed` flag; a bare `tabclose` lands on the tab to the right.
  -- not `tab close`: that is `:close` under the `:tab` modifier, which closes only the
  -- window once the zoomed tab has gained a split (a `]q` jump from a zoomed qf list)
  local origin = vim.t.zoom_origin
  vim.cmd 'tabclose'
  if origin and vim.api.nvim_tabpage_is_valid(origin) then
    vim.api.nvim_set_current_tabpage(origin)
  end
  return true
end

local function toggle_zoom()
  if M.unzoom() then
    return
  end
  if vim.fn.winnr '$' > 1 then
    local origin = vim.api.nvim_get_current_tabpage()
    vim.cmd 'tab split'
    vim.t.zoomed = true
    vim.t.zoom_origin = origin
  end
end

function M.setup()
  vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
  vim.keymap.set('n', '<C-l>', function()
    if not clear_multicursors() then
      vim.cmd.wincmd 'l'
    end
  end, { desc = 'Clear multicursors, else move focus to the right window' })
  vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
  vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })

  vim.keymap.set('n', '<leader>z', toggle_zoom, { desc = 'Toggle [Z]oom' })

  vim.keymap.set('n', '<leader>wh', '<cmd>vertical resize +5<CR>', { desc = 'Resize [H] left' })
  vim.keymap.set('n', '<leader>wl', '<cmd>vertical resize -5<CR>', { desc = 'Resize [L] right' })
  vim.keymap.set('n', '<leader>wj', resize_height 'resize -5', { desc = 'Resize [J] down' })
  vim.keymap.set('n', '<leader>wk', resize_height 'resize +5', { desc = 'Resize [K] up' })

  vim.keymap.set('n', '<leader>wH', '<cmd>vertical resize 1<CR>', { desc = 'Maximise [H] left (shrink width)' })
  vim.keymap.set('n', '<leader>wL', '<cmd>vertical resize 999<CR>', { desc = 'Maximise [L] right (expand width)' })
  vim.keymap.set('n', '<leader>wJ', resize_height 'resize 1', { desc = 'Maximise [J] down (shrink height)' })
  vim.keymap.set('n', '<leader>wK', resize_height 'resize 999', { desc = 'Maximise [K] up (expand height)' })

  vim.keymap.set('n', '<leader>w=', '<C-w>=', { desc = '[=] Equalise window sizes' })
end

return M
