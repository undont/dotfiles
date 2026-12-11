-- blink.cmp completion

-- the rest of the line is only closers and separators, as in `f(g(x|)),`
local function at_closing_tail()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  return vim.api.nvim_get_current_line():sub(col + 1):match '^[%)%]}"\'`,;%s]+$' ~= nil
end

return {
  {
    'saghen/blink.cmp',
    event = { 'InsertEnter', 'CmdlineEnter' },
    dependencies = {
      'rafamadriz/friendly-snippets',
      'giuxtaposition/blink-cmp-copilot',
      { 'mikavilpas/blink-ripgrep.nvim', version = '*' },
      {
        'L3MON4D3/LuaSnip',
        version = 'v2.*',
        build = 'make install_jsregexp',
        dependencies = { 'rafamadriz/friendly-snippets' },
        keys = {
          {
            '<C-k>',
            function()
              local ls = require 'luasnip'
              if ls.expand_or_jumpable() then
                ls.expand_or_jump()
              end
            end,
            mode = { 'i', 's' },
            desc = 'LuaSnip: Expand or jump to next placeholder',
          },
          {
            '<C-j>',
            function()
              local ls = require 'luasnip'
              if ls.jumpable(-1) then
                ls.jump(-1)
              end
            end,
            mode = { 'i', 's' },
            desc = 'LuaSnip: Jump to previous placeholder',
          },
        },
        config = function()
          require('luasnip.loaders.from_lua').load { paths = '~/.config/nvim/snippets/' }
        end,
      },
    },
    version = '*',
    ---@module 'blink.cmp'
    ---@type blink.cmp.Config
    opts = {
      enabled = function()
        local disabled_filetypes = { ['grug-far'] = true }
        return not disabled_filetypes[vim.bo.filetype]
      end,
      keymap = {
        preset = 'default',
        ['<C-space>'] = { 'show', 'show_documentation', 'hide_documentation' },
        -- cancel rather than hide: auto_insert previews the selected item into
        -- the buffer, and only cancel undoes that, so the typed text survives
        ['<C-e>'] = { 'cancel', 'fallback' },
        -- accept is a no-op without a selection, so with preselect off a bare
        -- <CR> falls through to a newline until an item is picked
        ['<CR>'] = { 'accept', 'fallback' },
        -- ghostty sends Shift+Enter as M-CR: a newline without accepting
        ['<M-CR>'] = {
          function(cmp)
            if cmp.is_visible() then
              cmp.cancel()
            end
            vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'n', false)
            return true
          end,
        },
        -- while the menu is open <Tab> takes the highlighted item; with none
        -- highlighted it jumps to the next snippet placeholder if there is one,
        -- else takes the top item. with no menu it goes to copilot ghost text,
        -- then snippet jumps, then a jump past a closing tail
        ['<Tab>'] = {
          function(cmp)
            if cmp.is_visible() then
              if not cmp.get_selected_item() and cmp.snippet_active { direction = 1 } then
                cmp.hide()
                return cmp.snippet_forward()
              end
              return cmp.select_and_accept()
            end
            local ok, suggestion = pcall(require, 'copilot.suggestion')
            if ok and suggestion.is_visible() then
              suggestion.accept()
              return true
            end
          end,
          'snippet_forward',
          function()
            if at_closing_tail() then
              -- blink maps with replace_keycodes = false
              return vim.keycode '<End>'
            end
          end,
          'fallback',
        },
        ['<S-Tab>'] = { 'snippet_backward', 'fallback' },
        ['<Up>'] = { 'select_prev', 'fallback' },
        ['<Down>'] = { 'select_next', 'fallback' },
        ['<C-p>'] = { 'select_prev', 'fallback' },
        ['<C-n>'] = { 'select_next', 'fallback' },
        ['<C-b>'] = { 'scroll_documentation_up', 'fallback' },
        ['<C-f>'] = { 'scroll_documentation_down', 'fallback' },
        ['<C-j>'] = { 'select_next', 'fallback' },
        ['<C-k>'] = { 'select_prev', 'fallback' },
      },
      appearance = {
        use_nvim_cmp_as_default = true,
        nerd_font_variant = 'mono',
      },
      completion = {
        accept = { auto_brackets = { enabled = true } },
        documentation = { auto_show = true, auto_show_delay_ms = 200 },
        list = {
          -- nothing is selected when the menu opens; <Tab> still takes the top
          -- item, and auto_insert only previews once a selection is made
          selection = { preselect = false, auto_insert = true },
        },
        menu = {
          draw = {
            columns = { { 'kind_icon' }, { 'label', 'label_description', gap = 1 }, { 'source_name' } },
          },
        },
      },
      fuzzy = {
        sorts = {
          'exact',
          'score',
          'sort_text',
          'kind',
          'label',
        },
      },
      sources = {
        default = { 'lazydev', 'prompt_skills', 'lsp', 'path', 'snippets', 'buffer', 'ripgrep', 'copilot' },
        providers = {
          lsp = {
            -- lua_ls keyword snippets (`do .. end`, `if .. then`) filter on their
            -- keyword, so typing `do` is an exact match and sorts first.
            -- `do return end` is offered on `return`, not `do`
            transform_items = function(_, items)
              local snippet = require('blink.cmp.types').CompletionItemKind.Snippet
              for _, item in ipairs(items) do
                if item.client_name == 'lua_ls' and item.kind == snippet and not item.filterText then
                  local keyword = item.label:match '^(%a+) '
                  if keyword and item.label ~= 'do return end' then
                    item.filterText = keyword
                  end
                end
              end
              return items
            end,
          },
          -- require() paths and plugin module annotations
          lazydev = {
            name = 'LazyDev',
            module = 'lazydev.integrations.blink',
            score_offset = 100,
          },
          -- skill names in harness prompt buffers only
          prompt_skills = {
            name = 'Skills',
            module = 'features.agent-prompt',
            score_offset = 100,
          },
          copilot = {
            name = 'copilot',
            module = 'blink-cmp-copilot',
            async = true,
            score_offset = 100,
          },
          snippets = {
            score_offset = -3,
            -- nvim/snippets is scanned ahead of friendly-snippets, so the first
            -- item for a prefix is the local override
            transform_items = function(_, items)
              local snippets = require 'features.snippets'
              local ft = vim.bo.filetype
              local seen, out = {}, {}
              for _, item in ipairs(items) do
                if not seen[item.label] and not snippets.is_blocked(item.label, ft) then
                  seen[item.label] = true
                  out[#out + 1] = item
                end
              end
              return out
            end,
          },
          -- short keywords are where buffer words are noisiest: a 3-char query
          -- fuzzy-matches unrelated identifiers and gets preselected
          buffer = { score_offset = -5, min_keyword_length = 4 },
          -- words from the rest of the project, ranked under buffer words. no
          -- search runs outside a git repo: the cwd fallback is off
          ripgrep = {
            name = 'Ripgrep',
            module = 'blink-ripgrep',
            score_offset = -8,
            opts = {
              prefix_min_len = 4,
              backend = {
                use = 'gitgrep-or-ripgrep',
                ripgrep = { project_root_fallback = false },
              },
            },
          },
        },
      },
      cmdline = {
        enabled = true,
        keymap = {
          preset = 'inherit',
          ['<CR>'] = {
            function(cmp)
              if cmp.is_visible() then
                return cmp.accept()
              end
            end,
            'fallback',
          },
          ['<Tab>'] = { 'show', 'select_next', 'fallback' },
          ['<S-Tab>'] = { 'select_prev', 'fallback' },
          ['<C-j>'] = { 'select_next', 'fallback' },
          ['<C-k>'] = { 'select_prev', 'fallback' },
          ['<C-space>'] = { 'show' },
        },
        sources = { 'cmdline', 'buffer' },
        completion = {
          menu = {
            auto_show = function()
              return false
            end,
          },
          list = {
            selection = { preselect = true, auto_insert = false },
          },
        },
      },
    },
    opts_extend = { 'sources.default' },
    config = function(_, opts)
      require('blink.cmp').setup(opts)
      require('features.lsp-capabilities').check_blink()
    end,
  },
}
