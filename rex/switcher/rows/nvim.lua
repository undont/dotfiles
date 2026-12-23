-- the panes running nvim, with its directory

local panes = require("switcher.rows.panes")

local M = {}

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    return panes.list(ctx, { nvim = true }, function(row, fg, home)
        local cwd = fg.cwd or ""
        if home and home ~= "" and cwd:sub(1, #home) == home then
            cwd = "~" .. cwd:sub(#home + 1)
        end
        row.cwd = cwd
        row.text = table.concat({ row.place, cwd }, " ")
    end)
end

return M
