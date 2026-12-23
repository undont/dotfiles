-- the origin session's tabs, or every session's

local server = require("switcher.server")
local shared = require("switcher.rows.shared")

local M = {}

---@param ctx rows.Context
---@param session_id string
---@param window rex.Window
---@return string "claude, nvim"
local function pane_names(ctx, session_id, window)
    local names = {}
    for _, pane in ipairs(server.terminals(window)) do
        local name = server.foreground_name((server.foreground(ctx.server, session_id, pane.block)))
        if name ~= "" then
            table.insert(names, name)
        end
    end
    return table.concat(names, ", ")
end

-- every pane's name, after the tab's own label when it has one
---@param ctx rows.Context
---@param session_id string
---@param window rex.Window
---@return string
local function tab_title(ctx, session_id, window)
    local names = pane_names(ctx, session_id, window)
    if server.is_default_tab_label(window.label) then
        return names ~= "" and names or window.label
    end
    return names ~= "" and window.label .. ": " .. names or window.label
end

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    if ctx.host and not ctx.all_sessions then
        return {}
    end
    local rows = {}
    for _, session in ipairs(server.sessions(ctx.server)) do
        local listed = ctx.all_sessions or session.session_id == ctx.origin_session
        local view = listed and server.attach(ctx.server, session.session_id)
        for n, window in ipairs(view and view.windows or {}) do
            local place = ctx.all_sessions and session.label .. ":" .. n or tostring(n)
            local title = tab_title(ctx, session.session_id, window)
            table.insert(rows, {
                id = window.window_id,
                host = ctx.host,
                label = title,
                place = place,
                session = session.session_id,
                window = window.window_id,
                view = window,
                shown_block = server.focused(window, ctx.switcher, ctx.origin_block),
                siblings = #view.windows - 1,
                text = shared.search_text(ctx, place, title),
            })
        end
    end
    return shared.by_recency(rows, "window")
end

return M
