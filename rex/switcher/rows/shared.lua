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
---@field text string what a search matches, besides the host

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

-- 45s, 12m, 1h03m
---@param seconds integer
---@return string
function M.elapsed(seconds)
    if seconds < 60 then
        return string.format("%ds", seconds)
    elseif seconds < 3600 then
        return string.format("%dm", math.floor(seconds / 60))
    end
    return string.format("%dh%02dm", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

return M
