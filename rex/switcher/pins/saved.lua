-- sessions pinned to a number, on any host, in a file on the machine running the app

local files = require("switcher.files")

local M = {}

M.SLOTS = 9

local PATH = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/rex/switcher-pins.json"

---@class pins.Pin
---@field host string a rex.servers() label, or "this mac"
---@field session string
---@field label string finds the session again when it was closed and made anew

---@alias pins.Pins table<string, pins.Pin> by slot, a string since json has no integer keys

---@return pins.Pins
function M.read()
    local text = rex.fs.read(PATH)
    return text and rex.json.decode(text) or {}
end

---@param pins pins.Pins
function M.save(pins)
    files.write(PATH, rex.json.encode(pins))
end

---@param pins pins.Pins
---@param host string
---@param session_id string
---@return string?
function M.slot_of(pins, host, session_id)
    for slot, pin in pairs(pins) do
        if pin.host == host and pin.session == session_id then
            return slot
        end
    end
end

-- unpins a session from the slot it's already in, and moves it from any other
---@param pins pins.Pins
---@param slot string
---@param pin pins.Pin
---@return pins.Pins
function M.toggle(pins, slot, pin)
    local current = M.slot_of(pins, pin.host, pin.session)
    local changed = {}
    for each, pinned in pairs(pins) do
        if each ~= current then
            changed[each] = pinned
        end
    end
    if current ~= slot then
        changed[slot] = pin
    end
    return changed
end

---@param sessions table[] as session.list returns them
---@param pin pins.Pin
---@return table?
function M.find(sessions, pin)
    local named
    for _, session in ipairs(sessions) do
        if session.session_id == pin.session then
            return session
        end
        if session.label == pin.label then
            named = named or session
        end
    end
    return named
end

return M
