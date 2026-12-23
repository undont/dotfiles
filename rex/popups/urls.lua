-- the URLs in a pane's scrollback for the URL list, newest first

local common = require("switcher.common")

local M = {}

-- drop trailing punctuation, and a trailing ) with no opening one in the URL
local function trim(url)
    url = url:gsub("[,.:;!?]+$", "")
    if not url:find("(", 1, true) then
        url = url:gsub("%)+$", "")
    end
    return url
end

---@return string[]
function M.find(session_id, block_id)
    local lines = common.text_lines(session_id, block_id)
    local found, seen = {}, {}
    for i = #lines, 1, -1 do
        for url in lines[i]:gmatch("https?://[^%]%[%s\"'<>{}|\\%^]+") do
            url = trim(url)
            if url ~= "" and not seen[url] then
                seen[url] = true
                table.insert(found, url)
            end
        end
    end
    return found
end

return M
