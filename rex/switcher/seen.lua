-- which statuses the rex app has shown you, from its preferences: rex's api doesn't
-- have this, and the format isn't documented

local constants = require("switcher.constants")

local M = {}

---@class switcher.Seen
---@field shown table<string, string> by block and record id, when the last status you saw was reported
---@field marked table<string, boolean> by block id, the ones you marked as unread

local NEEDS_YOU = { done = true, error = true, blocked = true }

---@param block string
---@param record? string nil for a pane's root record
---@return string
local function key(block, record)
    return block .. " " .. (record or "")
end

---@param xml string
---@param name string an array of flat dicts
---@return table<string, string>[]? entries nil without that array
local function entries(xml, name)
    local rest = xml:match("<key>" .. name:gsub("%.", "%%.") .. "</key>%s*(<array.*)")
    if not rest then
        return nil
    end
    local found = {}
    if rest:find("^<array/>") then
        return found
    end
    for dict in rest:match("^<array>(.-)</array>"):gmatch("<dict>(.-)</dict>") do
        local entry = {}
        for field, value in dict:gmatch("<key>([^<]*)</key>%s*<%a+>([^<]*)<") do
            entry[field] = value
        end
        table.insert(found, entry)
    end
    return found
end

---@param xml string the app's exported preferences
---@return switcher.Seen? nil when they don't have the statuses
function M.parse(xml)
    local receipts = entries(xml, "receipts")
    if not receipts then
        return nil
    end
    local shown, marked = {}, {}
    for _, receipt in ipairs(receipts) do
        if receipt.block and receipt.date then
            local id = key(receipt.block, receipt.record)
            local date = receipt.date:sub(1, 19)
            if date > (shown[id] or "") then
                shown[id] = date
            end
        end
    end
    for _, mark in ipairs(entries(xml, "Workspace.unreadMarks") or {}) do
        if mark.block then
            marked[mark.block] = true
        end
    end
    return { shown = shown, marked = marked }
end

---@return switcher.Seen? nil on a machine without the app
function M.read()
    if not constants.HAS_APP then
        return nil
    end
    local exported = rex.exec({ "/usr/bin/defaults", "export", "com.superlogical.rex", "-" })
    return exported and exported.ok and M.parse(exported.stdout) or nil
end

---@param seen? switcher.Seen
---@param row switcher.Row an agent's
---@return boolean
function M.is_unread(seen, row)
    if not seen then
        return false
    end
    if seen.marked[row.block] then
        return true
    end
    if not NEEDS_YOU[row.state] or not row.updated_at then
        return false
    end
    -- the preferences' dates are in whole seconds
    return row.updated_at:sub(1, 19) > (seen.shown[key(row.block, row.record)] or "")
end

return M
