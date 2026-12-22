-- each host's last rows, kept in a file so the switcher has something to show
-- while hub.lua connects

local common = require("common")

local M = {}

---@param host string
---@param view string
---@return string
local function path(host, view)
    return string.format("%s/switcher-%s-%s.json", common.CACHE, host:gsub("[^%w._-]", "_"), view)
end

---@param host string
---@param view string
---@param rows switcher.Row[]
function M.write(host, view, rows)
    local file = path(host, view)
    common.write_file(file .. ".tmp", rex.json.encode(rows))
    os.rename(file .. ".tmp", file)
end

---@param host string
---@param view string
---@return switcher.Row[]
function M.read(host, view)
    local text = common.read_file(path(host, view))
    return text and rex.json.decode(text) or {}
end

return M
