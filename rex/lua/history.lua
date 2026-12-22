-- the order of the tab history that nav.lua steps through and do/recent.lua
-- records: a jumplist, each tab once at its latest visit, oldest first

local M = {}

local MAX_ENTRIES = 100

---@param entries string[]
---@param tab string
local function move_to_end(entries, tab)
    for i = #entries, 1, -1 do
        if entries[i] == tab then
            table.remove(entries, i)
        end
    end
    table.insert(entries, tab)
end

-- after a visit the position is the newest entry
---@param entries string[] changed in place
---@param position integer entries back from the newest
---@param tab string
---@return boolean visited false when tab is the one at position
function M.visit(entries, position, tab)
    local left = entries[#entries - position]
    if left == tab then
        return false
    end
    if left then
        move_to_end(entries, left)
    end
    move_to_end(entries, tab)
    while #entries > MAX_ENTRIES do
        table.remove(entries, 1)
    end
    return true
end

return M
