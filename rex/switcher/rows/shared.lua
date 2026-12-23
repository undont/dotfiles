-- what every view's rows are made with. a row is plain data: the block lists its
-- own server and hub.lua another host's, so nothing in rows/ uses rex.tui

local recent = require("switcher.recent")

local M = {}

---@class rows.Context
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
---@param ctx rows.Context
---@param ... string
---@return string
function M.search_text(ctx, ...)
    return table.concat({ ctx.host or "", ... }, " ")
end

---@param rows switcher.Row[]
---@param kind "session"|"window"|"block"
---@return switcher.Row[]
function M.by_recency(rows, kind)
    return recent.sort(rows, kind, function(row)
        return row.id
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
