-- files under the cache directory, made on the first write

local M = {}

---@param path string
---@return string[] lines empty when the file doesn't exist
function M.read_lines(path)
    local lines = {}
    local text = rex.fs.read(path) or ""
    if text ~= "" and text:sub(-1) ~= "\n" then
        text = text .. "\n"
    end
    for line in text:gmatch("([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

-- rex swaps the file whole, so other processes can read it meanwhile
---@param path string
---@param text string
function M.write(path, text)
    rex.fs.mkdir((path:match("^(.*)/")))
    assert(rex.fs.write(path, text))
end

return M
