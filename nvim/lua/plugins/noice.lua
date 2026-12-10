-- noice: LSP hover and signature help rendering

-- noice deletes the hover buffer on BufLeave, which also closes any split still showing
-- it (the one :Man opens from the hover), so anything opened from a hover leaves it first
local function leave_hover()
  local hover = vim.api.nvim_get_current_win()
  vim.cmd.wincmd 'p'
  if vim.api.nvim_win_is_valid(hover) then
    vim.api.nvim_win_close(hover, true)
  end
end

-- file:// links open in the window the hover came from
local function open_link(url)
  local path, line = url:match '^(file://[^#]+)#L(%d+)'
  path = path or url:match '^file://[^#]+'
  if not path then
    return require('noice.util').open(url)
  end

  leave_hover()
  vim.cmd.edit(vim.fn.fnameescape(vim.uri.to_fname(path)))
  if line then
    vim.api.nvim_win_set_cursor(0, { tonumber(line), 0 })
  end
end

return {
  {
    'folke/noice.nvim',
    event = 'VeryLazy',
    dependencies = { 'MunifTanjim/nui.nvim' },
    init = function()
      vim.api.nvim_create_user_command('HoverMan', function(params)
        leave_hover()
        local range
        if params.range > 0 then
          range = { params.count }
        end
        vim.cmd.Man { args = params.fargs, range = range }
      end, { range = true, addr = 'other', nargs = '*', desc = ':Man from the window a hover came from' })
    end,
    opts = {
      cmdline = { enabled = false },
      messages = { enabled = false },
      popupmenu = { enabled = false },
      notify = { enabled = false },
      lsp = {
        hover = {
          enabled = true,
          silent = true,
          -- noice's K falls back to keywordprg when the cursor isn't on a link
          opts = { buf_options = { keywordprg = ':HoverMan' } },
        },
        -- signature help uses the hover view, whose default size covers the code being typed
        signature = {
          enabled = true,
          opts = {
            size = { max_width = 80, max_height = 5 },
            position = { row = 2, col = 0 },
          },
        },
        progress = { enabled = false },
        message = { enabled = false },
        override = {
          ['vim.lsp.util.convert_input_to_markdown_lines'] = true,
          ['vim.lsp.util.stylize_markdown'] = true,
        },
      },
      markdown = {
        hover = { ['%[.-%]%((%S-)%)'] = open_link },
      },
      presets = {
        lsp_doc_border = true,
        bottom_search = true,
        long_message_to_split = true,
      },
    },
  },
}
