-- a build log's blank lines are a single space (features/build.lua's
-- quickfix_text), which a trail listchar would draw
vim.opt_local.listchars:remove 'trail'

vim.keymap.set('n', '<C-c>', function()
  require('features.build').cancel()
end, { buffer = true, desc = 'Cancel the running :Run or picked build' })

-- in a zoomed qf list, <CR> leaves the zoom and jumps from the original tab, so
-- the entry opens in the normal layout. a loclist belongs to a window in the
-- zoom tab, so it keeps the default
vim.keymap.set('n', '<CR>', function()
  local loclist = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].loclist == 1
  local idx = vim.fn.line '.'
  if not loclist then
    require('core.windows').unzoom()
  end
  local ok, err = pcall(vim.cmd, (loclist and 'll ' or 'cc ') .. idx)
  if not ok then
    vim.notify(err, vim.log.levels.WARN)
  end
end, { buffer = true, desc = 'Jump to entry, leaving a zoomed qf list first' })
