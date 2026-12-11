-- dial: increment/decrement, including tailwind classes

return {
  {
    'monaqa/dial.nvim',
    keys = {
      {
        '<C-a>',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('increment', 'normal')
        end,
        desc = 'Increment',
      },
      {
        '<C-x>',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('decrement', 'normal')
        end,
        desc = 'Decrement',
      },
      {
        'g<C-a>',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('increment', 'gnormal')
        end,
        desc = 'Increment (sequential)',
      },
      {
        'g<C-x>',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('decrement', 'gnormal')
        end,
        desc = 'Decrement (sequential)',
      },
      {
        '<C-a>',
        mode = 'x',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('increment', 'visual')
        end,
        desc = 'Increment',
      },
      {
        '<C-x>',
        mode = 'x',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('decrement', 'visual')
        end,
        desc = 'Decrement',
      },
      {
        'g<C-a>',
        mode = 'x',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('increment', 'gvisual')
        end,
        desc = 'Increment (sequential)',
      },
      {
        'g<C-x>',
        mode = 'x',
        function()
          if not vim.bo.modifiable then
            return
          end
          require('dial.map').manipulate('decrement', 'gvisual')
        end,
        desc = 'Decrement (sequential)',
      },
    },
    config = function()
      local augend = require 'dial.augend'
      local config = require 'dial.config'
      local default = {
        augend.integer.alias.decimal,
        augend.integer.alias.hex,
        augend.constant.alias.bool,
        augend.date.alias['%Y-%m-%d'],
        augend.semver.alias.semver,
      }
      config.augends:register_group { default = default }
      -- a filetype list replaces default rather than extending it
      config.augends:on_filetype {
        zig = vim.list_extend({ augend.constant.new { elements = { 'const', 'var' } } }, default),
      }
    end,
  },

  {
    'ruicsh/tailwindcss-dial.nvim',
    dependencies = { 'monaqa/dial.nvim' },
    ft = { 'html', 'css', 'javascript', 'javascriptreact', 'typescript', 'typescriptreact', 'astro', 'vue', 'svelte' },
    opts = {},
  },
}
