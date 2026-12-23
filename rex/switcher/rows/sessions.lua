-- every session on a server

local server = require("switcher.server")
local shared = require("switcher.rows.shared")

local M = {}

-- the tab a session's row previews: the one h/l stepped to, else its current one
---@param ctx rows.Context
---@param view rex.View
---@return integer?
local function shown_tab(ctx, view)
    local stepped = ctx.stepped_tabs and ctx.stepped_tabs[view.session_id]
    local current
    for i, window in ipairs(view.windows) do
        if window.window_id == stepped then
            return i
        end
        if window.window_id == view.active_window_id then
            current = i
        end
    end
    return current
end

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    local rows = {}
    for _, session in ipairs(server.sessions(ctx.server)) do
        local view = server.attach(ctx.server, session.session_id)
        local tab = view and shown_tab(ctx, view)
        if tab then
            local window = view.windows[tab]
            table.insert(rows, {
                id = session.session_id,
                host = ctx.host,
                label = session.label,
                place = session.label,
                session = session.session_id,
                window = window.window_id,
                view = window,
                tab = tab,
                windows = view.windows,
                shown_block = server.focused(window, ctx.switcher, ctx.origin_block),
                text = shared.search_text(ctx, session.label),
            })
        end
    end
    return shared.by_recency(rows, "session")
end

return M
