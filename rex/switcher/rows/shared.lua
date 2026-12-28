-- what every view's rows are made with. a row is plain data: the block lists its
-- own server and hub.lua another host's, so nothing in rows/ uses rex.tui

local recent = require("switcher.recent")
local server = require("switcher.server")

local M = {}

---@class rows.Context
---@field server servers.Server
---@field host? string nil for the switcher's own server
---@field switcher string the switcher's block id
---@field origin_session string
---@field origin_block? string
---@field stepped_tabs? table<string, string> session id to the window [/] stepped to

---@class switcher.Row
---@field id string
---@field host? string nil for the switcher's own server
---@field label string
---@field place string where it is: "session", "session:tab" or "session:tab.pane"
---@field session string
---@field window? string the tab to jump to
---@field block? string the pane to jump to
---@field view rex.Window the tab to preview
---@field shown_block? string the pane the preview marks
---@field directory? string a program's
---@field since? number when its state started, for a list by priority
---@field text string what a search matches, besides the host
---@field is_empty? boolean stands in for a host without sessions, so it has no session, window or panes

-- the row's quoted place and its host, for a message about it
---@param row switcher.Row
---@return string
function M.where(row)
    local place = "'" .. row.place .. "'"
    return row.host and place .. " on " .. row.host or place
end

-- the server's sessions, most recently viewed first
---@param ctx rows.Context
---@return table[]
function M.sessions(ctx)
    return recent.sort(server.sessions(ctx.server), "session", function(session)
        return session.session_id
    end)
end

-- 45s, 12m, 19h, 2d
---@param seconds integer
---@return string
function M.elapsed(seconds)
    if seconds < 60 then
        return string.format("%ds", seconds)
    elseif seconds < 3600 then
        return string.format("%dm", math.floor(seconds / 60))
    elseif seconds < 86400 then
        return string.format("%dh", math.floor(seconds / 3600))
    end
    return string.format("%dd", math.floor(seconds / 86400))
end

-- since something happened, "now" under a minute
---@param seconds integer
---@return string
function M.ago(seconds)
    return seconds < 60 and "now" or M.elapsed(seconds)
end

-- whether a row is in a state, for a view's counts
---@param state string
---@return fun(row: switcher.Row): boolean
function M.in_state(state)
    return function(row)
        return row.state == state
    end
end

return M
