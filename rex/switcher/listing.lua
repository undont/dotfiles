-- each view's rows, as plain data. the switcher lists its own server with this,
-- and hub.lua another host's, so no rex.tui here

local common = require("switcher.common")
local panes = require("switcher.panes")
local terminal = require("switcher.terminal")

local M = {}

M.AGENTS = { "claude", "codex", "opencode", "pi" }
local IS_AGENT = {}
for _, name in ipairs(M.AGENTS) do
    IS_AGENT[name] = true
end

---@class listing.Context
---@field server servers.Server
---@field host? string nil for the switcher's own server
---@field switcher string the switcher's block id
---@field origin_session string
---@field origin_block? string
---@field all_sessions? boolean
---@field stepped_tabs? table<string, string> session id to the window h/l stepped to

---@class switcher.Row
---@field id string
---@field host? string nil for the switcher's own server
---@field label string
---@field place string where it is: "session", "session:tab" or "session:tab.pane"
---@field session string
---@field window? string the tab to jump to
---@field block? string the pane to jump to
---@field view rex.Window the tab to preview
---@field shown_block? string the pane the preview marks, or shows alone
---@field directory? string a program's
---@field text string what a search matches

-- the row's quoted place and its host, for a message about it
---@param row switcher.Row
---@return string
function M.where(row)
    local place = "'" .. row.place .. "'"
    return row.host and place .. " on " .. row.host or place
end

-- a search for a host's name finds its rows
---@param ctx listing.Context
---@param ... string
---@return string
local function search_text(ctx, ...)
    return table.concat({ ctx.host or "", ... }, " ")
end

---@param rows switcher.Row[]
---@param kind "session"|"window"|"block"
---@return switcher.Row[]
local function by_recency(rows, kind)
    return common.sort_recent(rows, kind, function(row)
        return row.id
    end)
end

-- the tab a session's row previews: the one h/l stepped to, else its current one
---@param ctx listing.Context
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

---@param ctx listing.Context
---@return switcher.Row[]
function M.sessions(ctx)
    local rows = {}
    for _, session in ipairs(panes.sessions(ctx.server)) do
        local view = panes.attach(ctx.server, session.session_id)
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
                shown_block = panes.focused(window, ctx.switcher, ctx.origin_block),
                text = search_text(ctx, session.label),
            })
        end
    end
    return by_recency(rows, "session")
end

-- every pane's name, after the tab's own label when it has one
---@param ctx listing.Context
---@param session_id string
---@param window rex.Window
---@return string
local function tab_title(ctx, session_id, window)
    local names = panes.names(ctx.server, session_id, window)
    if common.is_default_tab_label(window.label) then
        return names ~= "" and names or window.label
    end
    return names ~= "" and window.label .. ": " .. names or window.label
end

-- the origin session's tabs, or every session's
---@param ctx listing.Context
---@return switcher.Row[]
function M.tabs(ctx)
    if ctx.host and not ctx.all_sessions then
        return {}
    end
    local rows = {}
    for _, session in ipairs(panes.sessions(ctx.server)) do
        local listed = ctx.all_sessions or session.session_id == ctx.origin_session
        local view = listed and panes.attach(ctx.server, session.session_id)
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
                shown_block = panes.focused(window, ctx.switcher, ctx.origin_block),
                siblings = #view.windows - 1,
                text = search_text(ctx, place, title),
            })
        end
    end
    return by_recency(rows, "window")
end

-- the panes running one of the programs; detail adds a program's own fields
---@param ctx listing.Context
---@param wanted table<string, boolean>
---@param detail fun(row: switcher.Row, foreground: table, home?: string)
---@return switcher.Row[]
local function program_rows(ctx, wanted, detail)
    local rows = {}
    for _, session in ipairs(panes.sessions(ctx.server)) do
        local view = panes.attach(ctx.server, session.session_id)
        for tab, window in ipairs(view and view.windows or {}) do
            for _, pane in ipairs(panes.terminals(window)) do
                local fg, home = panes.foreground(ctx.server, session.session_id, pane.block)
                local program = fg and common.program_name(fg)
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
    return by_recency(rows, "block")
end

---@param ctx listing.Context
---@param row switcher.Row
---@return string state, string age how long ago a waiting agent reported it
local function agent_status(ctx, row)
    local reported = terminal(ctx.server, row.session, row.block, "program_status")
    local state, updated = "", ""
    for _, record in ipairs(reported and reported.records or {}) do
        if record.app or record.effective_app then
            state, updated = record.state or "", record.updated_at or ""
        end
    end
    -- a working agent updates constantly
    if state == "" or state == "working" or updated == "" then
        return state, ""
    end
    return state, common.elapsed(math.max(0, math.floor(rex.time.now() - rex.time.parse(updated))))
end

---@param ctx listing.Context
---@return switcher.Row[]
function M.agents(ctx)
    return program_rows(ctx, IS_AGENT, function(row)
        local title = terminal(ctx.server, row.session, row.block, "title")
        row.state, row.age = agent_status(ctx, row)
        -- an agent's title starts with a spinner glyph
        row.title = (title and title.title or ""):gsub("^[^%w]*", "")
        row.text = search_text(ctx, row.place, row.label, row.title, row.state)
    end)
end

---@param ctx listing.Context
---@return switcher.Row[]
function M.nvim(ctx)
    return program_rows(ctx, { nvim = true }, function(row, fg, home)
        local cwd = fg.cwd or ""
        if home and home ~= "" and cwd:sub(1, #home) == home then
            cwd = "~" .. cwd:sub(#home + 1)
        end
        row.cwd = cwd
        row.text = search_text(ctx, row.place, cwd)
    end)
end

-- running commands, then recently finished ones, from the host's own records. a
-- host without the action has none
---@param ctx listing.Context
---@return switcher.Row[]
function M.processes(ctx)
    local reply = ctx.server.call("client.action", { action = "list_processes" })
    local rows = {}
    for _, process in ipairs(reply and reply.result or {}) do
        table.insert(rows, {
            id = string.format("%s %d", process.block, process.epoch),
            host = ctx.host,
            label = process.label,
            place = process.place,
            session = process.session,
            window = process.window.window_id,
            block = process.block,
            view = process.window,
            shown_block = process.block,
            type = process.type,
            state = process.state,
            epoch = process.epoch,
            age = process.age,
            text = search_text(ctx, process.place, process.label, process.state),
        })
    end
    return rows
end

return M
