-- every pane on a server, with its program and title

local panes = require("switcher.rows.panes")
local server = require("switcher.server")

local M = {}

-- the pane's title without the program's name, which has a column of its own
---@param title string
---@param program string
---@return string
local function short_title(title, program)
    -- an agent's can start with a spinner glyph
    title = title:gsub("^[\194-\244][\128-\191]*%s+", "")
    if title == program then
        return ""
    end
    if title:sub(1, #program + 1) == program .. " " then
        return title:sub(#program + 2)
    end
    return title
end

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    return panes.list(ctx, nil, function(row, fg)
        local reported = server.terminal(ctx.server, row.session, row.block, "title")
        local title = reported and reported.title or ""
        if title == "" then
            title = server.foreground_name(fg)
        end
        row.program = row.label
        row.title = short_title(title, row.program)
        if row.title ~= "" then
            row.label = row.title
        end
        row.text = table.concat({ row.place, row.program, row.title }, " ")
    end)
end

return M
