-- the file paths in a pane's scrollback for the path list, newest first

local M = {}

-- drop the brackets, quotes and punctuation around a path, and the colon after a
-- line number
local function trim(token)
    return (token:gsub("^[%(%[{<\"'`]+", ""):gsub("[%)%]}>\"'`,.;:!?]+$", ""))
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

---@class paths.Item: picklist.Item text is the path, with its line when it has one
---@field path string
---@field line? string

---@param token string
---@return paths.Item
local function parse(token)
    token = trim(token)
    local path, line = token:match("^(.-):(%d+):?%d*$")
    if path then
        return { text = path .. ":" .. line, path = path, line = line }
    end
    return { text = token, path = token }
end

---@param lines string[]
---@return paths.Item[]
function M.find(lines)
    local found, seen, maybe = {}, {}, {}
    for i = #lines, 1, -1 do
        for token in lines[i]:gmatch("%S+") do
            local item = parse(token)
            local kind = classify(item.path)
            if kind and not seen[item.text] then
                seen[item.text] = true
                table.insert(kind == "sure" and found or maybe, item)
            end
        end
    end
    for _, item in ipairs(maybe) do
        table.insert(found, item)
    end
    return found
end

return M
