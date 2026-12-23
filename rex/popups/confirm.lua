-- the prompt behind the kill keys: asks, then kills the session or tab it was
-- opened over. lua/actions.lua opens it in a floating layer

local common = require("switcher.common")
local focus = require("switcher.focus")
local kills = require("switcher.kills")
local panes = require("switcher.panes")
local prompt = require("switcher.ui.prompt")

-- the tab's label, or what its focused pane runs when it has none
---@param self table
---@param window rex.Window
---@return string
local function tab_name(self, window)
    if not common.is_default_tab_label(window.label) then
        return window.label
    end
    return common.foreground_name((panes.foreground(rex, self.options.session, self.options.block)))
end

---@param self table
---@return kills.Row
local function session_row(self)
    local label = common.session_label(self.options.session) or ""
    return { session = self.options.session, label = label, place = label }
end

---@param self table
---@param view rex.View
---@return kills.Row
local function tab_row(self, view)
    local window = common.find_window(view, self.options.window)
    local label = tab_name(self, window)
    return {
        session = self.options.session,
        window = window.window_id,
        label = label,
        place = label,
        siblings = #view.windows - 1,
    }
end

rex.block_type({
    name = "com.dotfiles.switcher.confirm",
    title = "Confirm",
    options = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        kind = "string",
    },
    create = function(self)
        -- rex only changes a session it's attached to
        local view = panes.attach(rex, self.options.session)
        if self.options.kind == "session" then
            kills.session(self, session_row(self))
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
