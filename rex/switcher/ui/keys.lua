-- key names, for the switcher and the lists

local M = {}

-- a shifted character goes by what it types, such as G or }. rex servers up to
-- 1.1.0-preview.3 call those shift+g and shift+]
---@param ev { key: string, text?: string }
---@return string
function M.name(ev)
    if ev.text and ev.key:find("^shift%+.$") then
        return ev.text
    end
    return ev.key
end

return M
