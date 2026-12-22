-- line files under ~/.cache/rex

local M = {}

local DIR = (os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")) .. "/rex/"

---@param name string
---@return string[] lines empty when the file doesn't exist
function M.read_lines(name)
    local lines = {}
    local f = io.open(DIR .. name, "r")
    if f then
        for line in f:lines() do
            table.insert(lines, line)
        end
        f:close()
    end
    return lines
end

---@param name string
---@param text string
function M.write(name, text)
    local f = assert(io.open(DIR .. name, "w"))
    f:write(text)
    f:close()
end

---@param name string
---@param lines string[]
function M.write_lines(name, lines)
    M.write(name, table.concat(lines, "\n") .. "\n")
end

return M
