-- runs launchers/bin/query.sh, which has the launchers and builds the sessions

local commands = require("popups.commands")

local M = {}

---@param text string
---@return string
function M.without_colour(text)
    return (text:gsub("\27%[[%d;]*m", ""))
end

---@class launchers.Input
---@field env? string[] NAME=value
---@field stdin? string

---@param input launchers.Input
---@param ... string query.sh's arguments
---@return string? output, string? err
function M.query(input, ...)
    local command = { "/usr/bin/env", unpack(input.env or {}) }
    for _, arg in ipairs(commands.repo_script("launchers/bin/query.sh", ...)) do
        table.insert(command, arg)
    end
    local result, err = rex.exec(command, { stdin = input.stdin })
    if not result then
        return nil, tostring(err)
    end
    if not result.ok then
        return nil, M.without_colour(result.stderr)
    end
    return result.stdout
end

return M
