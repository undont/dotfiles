-- the prompt behind the kill keys: asks, then kills the session, tab or pane it
-- was opened over. lua/actions.lua opens it in a floating layer

local PLUGIN = require("popups.plugin")
local focus = require("switcher.focus")
local kills = require("switcher.kills")
local prompt = require("switcher.ui.prompt")
local server = require("switcher.server")

-- the tab's label, or what its focused pane runs when it has none
---@param self table
---@param window rex.Window
---@return string
local function tab_name(self, window)
    if not server.is_default_tab_label(window.label) then
        return window.label
    end
    return server.foreground_name((server.foreground(rex, self.options.session, self.options.block)))
end

---@param self table
---@return kills.Row
local function session_row(self)
    local label = server.session_label(rex, self.options.session) or ""
    return { session = self.options.session, label = label, place = label }
end

---@param self table
---@param view rex.View
---@return kills.Row
local function tab_row(self, view)
    local window = server.find_window(view, self.options.window)
    local label = tab_name(self, window)
    return {
        session = self.options.session,
        window = window.window_id,
        label = label,
        place = label,
        siblings = #view.windows - 1,
    }
end

---@param self table
---@param view rex.View
---@return switcher.Row
local function pane_row(self, view)
    local row = tab_row(self, view)
    row.label = server.foreground_name((server.foreground(rex, row.session, self.options.block)))
    row.view = server.find_window(view, row.window)
    row.block = self.options.block
    return row
end

local TITLES = { session = "Kill session", tab = "Kill tab", pane = "Kill pane" }

rex.block_type({
    name = PLUGIN .. ".confirm",
    title = "Confirm",
    options = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        kind = "string",
    },
    create = function(self)
        self:set_title(TITLES[self.options.kind])
        -- rex only changes a session it's attached to
        local view = server.attach(rex, self.options.session)
        if self.options.kind == "session" then
            kills.session(self, session_row(self))
        elseif self.options.kind == "pane" then
            kills.pane(self, pane_row(self, view))
        else
            kills.tab(self, tab_row(self, view))
        end
    end,
    key = function(self, ev)
        if not self.cache.prompt then
            return
        end
        prompt.key(self, ev)
        if self.cache.closed then
            return
        end
        if self.cache.prompt then
            self:redraw()
        else
            focus.back(self)
        end
    end,
    draw = function(self, frame)
        -- rex can draw before create returns
        if self.cache.prompt then
            prompt.draw_centred(frame, self.cache.prompt)
        end
    end,
})
