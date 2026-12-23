-- each host's last rows, kept in a file so the switcher has something to show
-- while hub.lua connects. the file is on the switcher's own machine

local common = require("switcher.common")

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
    local file, text = path(host, view), rex.json.encode(rows)
    if common.read_file(file) == text then
        return
    end
    local tmp = file .. ".tmp"
    common.write_file(tmp, text)
    if not os.rename(tmp, file) then
        -- the first write on a machine without the cache directory
        rex.exec({ "mkdir", "-p", common.CACHE })
        common.write_file(tmp, text)
        os.rename(tmp, file)
    end
end

---@param host string
---@param view string
---@return switcher.Row[]
function M.read(host, view)
    local text = common.read_file(path(host, view))
    return text and rex.json.decode(text) or {}
end

return M
