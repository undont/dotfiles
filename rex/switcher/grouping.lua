-- listing a view by priority instead of by session. each view's choice is kept for the
-- next switcher on this machine

local constants = require("switcher.constants")
local files = require("switcher.files")

local M = {}

---@class switcher.Priority
---@field states string[]
---@field title string its group's header

---@param row switcher.Row
---@return string
function M.session_name(row)
    return row.place:match("^(.*):")
end

-- a row's session, and its host unless that's the machine running the app
---@param row switcher.Row
---@param home? string the switcher's own host
---@return string
function M.place(row, home)
    local host = row.host or home
    if not host or host == constants.THIS_MACHINE then
        return M.session_name(row)
    end
    return M.session_name(row) .. " · " .. host
end

---@param view string
---@return string
local function path(view)
    return constants.CACHE .. "/switcher-grouping/" .. view
end

---@param view string
---@return boolean
function M.is_by_priority(view)
    return rex.fs.read(path(view)) == "priority"
end

---@param view string
---@param by_priority boolean
function M.save(view, by_priority)
    files.write(path(view), by_priority and "priority" or "session")
end

-- a row without a known state goes in the last group
---@param priorities switcher.Priority[]
---@param row switcher.Row
---@return integer
function M.rank(priorities, row)
    for i, priority in ipairs(priorities) do
        for _, state in ipairs(priority.states) do
            if state == row.state then
                return i
            end
        end
    end
    return #priorities
end

-- by priority, then newest first, then as they were
---@param rows switcher.Row[]
---@param priorities switcher.Priority[]
---@return switcher.Row[]
function M.sorted(rows, priorities)
    local ranked = {}
    for i, row in ipairs(rows) do
        ranked[i] = { row = row, rank = M.rank(priorities, row), since = row.since or 0, index = i }
    end
    table.sort(ranked, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        elseif a.since ~= b.since then
            return a.since > b.since
        end
        return a.index < b.index
    end)
    local sorted = {}
    for i, entry in ipairs(ranked) do
        sorted[i] = entry.row
    end
    return sorted
end

return M
