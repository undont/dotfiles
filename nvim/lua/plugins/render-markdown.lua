-- render-markdown: in-buffer rendering. lifts conceallevel to 3 while rendered

-- false for `cursorlineopt=number`, which only highlights the line number
local function cursorline_paints_row()
  if not vim.o.cursorline then
    return false
  end
  local opt = vim.o.cursorlineopt
  return opt:find('both', 1, true) ~= nil or opt:find('line', 1, true) ~= nil
end

-- keeps the cursor row rendered in normal mode
local function anti_conceal()
  if not cursorline_paints_row() then
    return { enabled = false }
  end
  return {
    ignore = {
      -- the code background would cover cursorline
      code_background = false,
      callout = true,
      check_icon = true,
      check_scope = true,
      code_border = true,
      code_language = true,
      dash = true,
      head_background = true,
      head_border = true,
      head_icon = true,
      latex = true,
      link = true,
      quote = true,
      table_border = true,
    },
  }
end

return {
  {
    'MeanderingProgrammer/render-markdown.nvim',
    ft = { 'markdown' },
    dependencies = { 'nvim-treesitter/nvim-treesitter', 'echasnovski/mini.nvim' },
    keys = {
      { '<leader>mr', '<cmd>RenderMarkdown buf_toggle<CR>', desc = 'Toggle markdown render', ft = 'markdown' },
    },
    opts = function()
      return {
        anti_conceal = anti_conceal(),
        win_options = { concealcursor = { rendered = 'nvic' } },
        heading = {
          sign = false,
          icons = {},
          backgrounds = {},
          width = 'block',
        },
        bullet = { enabled = false },
        sign = { enabled = false },
      }
    end,
  },
}
