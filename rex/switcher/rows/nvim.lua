-- the panes running nvim, with its directory

local programs = require("switcher.rows.programs")
local shared = require("switcher.rows.shared")

local M = {}

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    return programs.list(ctx, { nvim = true }, function(row, fg, home)
        local cwd = fg.cwd or ""
        if home and home ~= "" and cwd:sub(1, #home) == home then
            cwd = "~" .. cwd:sub(#home + 1)
        end
        row.cwd = cwd
        row.text = shared.search_text(ctx, row.place, cwd)
    end)
end

return M
