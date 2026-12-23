-- each host's last rows, kept in a file so the switcher has something to show
-- while hub.lua connects. the file is on the switcher's own machine

local constants = require("switcher.constants")
local files = require("switcher.files")

local M = {}

---@param host string
---@param view string
---@return string
local function path(host, view)
    return string.format("%s/switcher-%s-%s.json", constants.CACHE, host:gsub("[^%w._-]", "_"), view)
end

---@param host string
---@param view string
---@param rows switcher.Row[]
function M.write(host, view, rows)
    local file, text = path(host, view), rex.json.encode(rows)
    if rex.fs.read(file) ~= text then
        files.replace(file, text)
    end
end

---@param host string
---@param view string
---@return switcher.Row[]
function M.read(host, view)
    local text = rex.fs.read(path(host, view))
    return text and rex.json.decode(text) or {}
end

return M
