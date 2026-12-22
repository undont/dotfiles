-- the prompt behind the kill keys: asks, then kills the session or tab it was
-- opened over. lua/actions.lua opens it in a floating layer

local common = require("common")
local focus = require("plugins.focus")
local panes = require("plugins.panes")
local prompt = require("plugins.prompt")

---@class confirm.Kind
---@field title string
---@field question fun(self: table): string
---@field kill fun(self: table): string? err

---@type table<string, confirm.Kind>
local KINDS = {}

KINDS.session = {
    title = "Kill session",
    question = function(self)
        return string.format("Kill session '%s'?", common.session_label(self.options.session) or "")
    end,
    -- this block is in the session, so the app leaves it first
    kill = function(self)
        local other = panes.other_session(self.options.session)
        if not other then
            return "It's the only session."
        end
        focus.select(self, other)
        self.cache.closed = true
        local _, err = rex.call("session.destroy", { session_id = self.options.session })
        return err
    end,
}

-- the tab's label, or what its focused pane runs when it has none
---@param self table
---@return string
local function tab_name(self)
    local origin, view = self.options, self.cache.view
    local window = view and common.find_window(view, origin.window)
    if window and not common.is_default_tab_label(window.label) then
        return window.label
    end
    return common.foreground_name((panes.foreground(rex, origin.session, origin.block)))
end

KINDS.tab = {
    title = "Kill tab",
    question = function(self)
        return string.format("Kill tab '%s'?", tab_name(self))
    end,
    -- takes this block with it
    kill = function(self)
        self.cache.closed = true
        local args = { session_id = self.options.session, window_id = self.options.window }
        local _, err = rex.call("session.close_window", args)
        return err
    end,
}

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
        local kind = KINDS[self.options.kind]
        -- rex only changes a session it's attached to
        self.cache.view = panes.attach(rex, self.options.session)
        prompt.confirm(self, kind.title, kind.question(self), function()
            local err = kind.kill(self)
            if err then
                self.cache.closed = false
                prompt.notice(self, kind.title, tostring(err))
            end
        end)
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
