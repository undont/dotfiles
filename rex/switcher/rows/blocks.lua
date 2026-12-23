-- every pane on a server: sessions by recency, and their panes in layout order

local recent = require("switcher.recent")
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
---@param session_id string
---@param block_id string
---@return string program, string title
local function describe(ctx, session_id, block_id)
    local fg = server.foreground(ctx.server, session_id, block_id)
    local program = fg and server.program_name(fg) or "shell"
    local reported = server.terminal(ctx.server, session_id, block_id, "title")
    local title = reported and reported.title or ""
    if title == "" then
        title = server.foreground_name(fg)
    end
    return program, short_title(title, program)
end

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    local sessions = recent.sort(server.sessions(ctx.server), "session", function(session)
        return session.session_id
    end)
    local rows = {}
    for _, session in ipairs(sessions) do
        local view = server.attach(ctx.server, session.session_id)
        for tab, window in ipairs(view and view.windows or {}) do
            for _, pane in ipairs(server.terminals(window)) do
                local program, title = describe(ctx, session.session_id, pane.block)
                local place = string.format("%s:%d.%d", session.label, tab, pane.index)
                table.insert(rows, {
                    id = pane.block,
                    host = ctx.host,
                    label = title ~= "" and title or program,
                    program = program,
                    title = title,
                    place = place,
                    session = session.session_id,
                    session_label = session.label,
                    window = window.window_id,
                    block = pane.block,
                    view = window,
                    shown_block = pane.block,
                    siblings = #view.windows - 1,
                    text = table.concat({ place, program, title }, " "),
                })
            end
        end
    end
    return rows
end

return M
