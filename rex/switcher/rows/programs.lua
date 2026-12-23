-- the panes running given programs, for the agent and nvim views

local server = require("switcher.server")
local shared = require("switcher.rows.shared")

local M = {}

-- detail adds a program's own fields
---@param ctx rows.Context
---@param wanted table<string, boolean>
---@param detail fun(row: switcher.Row, foreground: table, home?: string)
---@return switcher.Row[]
function M.list(ctx, wanted, detail)
    local rows = {}
    for _, session in ipairs(server.sessions(ctx.server)) do
        local view = server.attach(ctx.server, session.session_id)
        for tab, window in ipairs(view and view.windows or {}) do
            for _, pane in ipairs(server.terminals(window)) do
                local fg, home = server.foreground(ctx.server, session.session_id, pane.block)
                local program = fg and server.program_name(fg)
                if wanted[program] then
                    local row = {
                        id = pane.block,
                        host = ctx.host,
                        label = program,
                        place = string.format("%s:%d.%d", session.label, tab, pane.index),
                        session = session.session_id,
                        window = window.window_id,
                        block = pane.block,
                        view = window,
                        shown_block = pane.block,
                        directory = fg.cwd,
                    }
                    detail(row, fg, home)
                    table.insert(rows, row)
                end
            end
        end
    end
    return shared.by_recency(rows, "block")
end

return M
