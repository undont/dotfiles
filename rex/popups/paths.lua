-- the file paths in a pane's scrollback for the path list, newest first

local common = require("switcher.common")

local M = {}

local function clean(token)
    token = token:gsub("^[%(%[{<\"'`]+", ""):gsub("[%)%]}>\"'`,.;!?]+$", "")
    return (token:gsub(":%d+:?%d*$", ""))
end

local SEGMENT = "[%w_.@+-]+"

-- "sure": prefixed, or has an extension or a second slash. "maybe": a bare dir
-- or one-segment absolute (maps/geospatial, /tmp), which also matches JS/TS and
-- slash commands, so it is listed after the sure ones
local function classify(token)
    if token:find("://", 1, true) then
        return nil
    end
    if token:match("^~/.") or token:match("^%.%.?/.") then
        return "sure"
    end
    if token:match("^/" .. SEGMENT .. "/.") then
        return "sure"
    end
    if not token:match("^[%w_.@+/-]+$") then
        return nil
    end
    if not token:find("/", 1, true) or not token:match("%a%a") then
        return nil
    end
    local _, slashes = token:gsub("/", "")
    if slashes >= 2 or token:match("%.%w+$") then
        return "sure"
    end
    return "maybe"
end

---@return string[]
function M.find(session_id, block_id)
    local lines = common.text_lines(session_id, block_id)
    local found, seen, maybe = {}, {}, {}
    for i = #lines, 1, -1 do
        for token in lines[i]:gmatch("%S+") do
            local path = clean(token)
            local kind = classify(path)
            if kind and not seen[path] then
                seen[path] = true
                if kind == "sure" then
                    table.insert(found, path)
                else
                    table.insert(maybe, path)
                end
            end
        end
    end
    for _, path in ipairs(maybe) do
        table.insert(found, path)
    end
    return found
end

return M
