-- the most recently viewed order, from the visits history/watcher.lua logs

local constants = require("switcher.constants")
local files = require("switcher.files")
local server = require("switcher.server")

local M = {}

-- the logged column each kind of id is in
local COLUMNS = { session = 1, window = 2, block = 3 }

---@param column integer
---@return table<string, integer> visit each id's last one, counting up
local function last_visits(column)
    local visit = {}
    for i, line in ipairs(files.read_lines(constants.CACHE .. "/recent")) do
        local fields = {}
        for field in (line .. "\t"):gmatch("([^\t]*)\t") do
            table.insert(fields, field)
        end
        local id = fields[column]
        if id and id ~= "" then
            visit[id] = i
        end
    end
    return visit
end

-- rows never viewed keep their order, after the rest
---@generic T
---@param rows T[]
---@param kind "session"|"window"|"block"
---@param id fun(row: T): string
---@return T[]
function M.sort(rows, kind, id)
    local visit = last_visits(COLUMNS[kind])
    local viewed, rest = {}, {}
    for _, row in ipairs(rows) do
        table.insert(visit[id(row)] and viewed or rest, row)
    end
    table.sort(viewed, function(a, b)
        return visit[id(a)] > visit[id(b)]
    end)
    for _, row in ipairs(rest) do
        table.insert(viewed, row)
    end
    return viewed
end

-- the most recently viewed session on this server that isn't session_id
---@param session_id string
---@return string?
function M.other_session(session_id)
    local sessions = M.sort(server.sessions(rex), "session", function(session)
        return session.session_id
    end)
    for _, session in ipairs(sessions) do
        if session.session_id ~= session_id then
            return session.session_id
        end
    end
end

return M
