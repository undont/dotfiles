-- the launcher's screens: each is a list, over the one it was opened from

local focus = require("switcher.focus")
local picklist = require("popups.picklist")

local M = {}

---@class launchers.Screen
---@field list? table picklist's state, while another screen is over this one
---@field options? picklist.Options
---@field look picklist.Look
---@field keys table<string, fun(self: table, item?: picklist.Item)>
---@field needs_no_row? table<string, boolean>
---@field cancelled? fun() runs after q or esc leaves it

local style = rex.tui.style
M.TITLE = style({ fg = 2, bold = true })
M.WARNING = style({ fg = 3 })
M.MOVES = {
    { key = "j/k", label = "move" },
    { key = "g/G", label = "top/bottom" },
    { key = "d/u", label = "half page" },
}

---@param self table
---@return launchers.Screen
function M.top(self)
    return self.cache.screens[#self.cache.screens]
end

---@param self table
---@param new launchers.Screen
function M.push(self, new)
    if M.top(self) then
        M.top(self).list = self.cache.list
    end
    table.insert(self.cache.screens, new)
    picklist.create(self, new.options)
end

---@param self table
function M.back(self)
    table.remove(self.cache.screens)
    if M.top(self) then
        self.cache.list = M.top(self).list
    else
        focus.back(self)
    end
end

-- shows a message, then runs something that blocks
---@param self table
---@param message string
---@param run fun()
function M.after_message(self, message, run)
    self.cache.message = message
    self:after(0, function()
        run()
        self.cache.message = nil
        if not self.cache.closed then
            self:redraw()
        end
    end)
end

return M
