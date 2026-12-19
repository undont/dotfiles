-- `gf` follows `[[wiki]]` and `[text](target)` links from anywhere inside them (wiki.lua)

vim.opt_local.suffixesadd:prepend '.md'
vim.opt_local.includeexpr = "v:lua.require'wiki'.resolve(v:fname)"
vim.opt_local.spell = true
vim.keymap.set('n', 'gf', function()
  require('wiki').follow()
end, { buffer = true, desc = 'Follow markdown link' })
vim.opt_local.showbreak = '↪ '
