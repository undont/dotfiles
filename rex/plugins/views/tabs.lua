-- the tab view: this session's tabs, or every session's on every host

local common = require("common")
local focus = require("plugins.focus")
local logo = require("plugins.logo")
local panes = require("plugins.panes")
local prompt = require("plugins.prompt")
local remotes = require("plugins.remotes")

-- the sessions on the row's own host, most recently viewed first
---@param self table
---@param row switcher.Row
---@return { id: string, text: string }[]
local function sessions_beside(self, row)
    if row.host then
        return self.cache.remotes[row.host].sessions
    end
    local sessions = {}
    for _, session in ipairs(panes.sessions(rex)) do
        table.insert(sessions, { id = session.session_id, text = session.label })
    end
    return common.sort_recent(sessions, "session", function(session)
        return session.id
    end)
end

local function move(self, row)
    if row.siblings == 0 then
        prompt.notice(self, "Move tab", "Can't move '" .. row.label .. "': it's the session's only tab.")
        return
    end
    local targets = {}
    for _, session in ipairs(sessions_beside(self, row)) do
        if session.id ~= row.session then
            table.insert(targets, session)
        end
    end
    if #targets == 0 then
        prompt.notice(self, "Move tab", "Can't move '" .. row.label .. "': there's no other session.")
        return
    end
    prompt.choose(self, "Move '" .. row.label .. "' to", targets, function(to)
        local err = remotes.perform(self, row.host, {
            { method = "session.attach", args = { session_id = to } },
            {
                method = "session.transfer_window",
                args = { session_id = row.session, window_id = row.window, to_session_id = to },
            },
        })
        if row.host then
            focus.jump_to(self, { host = row.host, session = to, window = row.window })
            return
        end
        if err then
            prompt.notice(self, "Move tab", err)
            return
        end
        -- the pane this was opened over moved too when it's in that tab
        if row.window == self.options.window then
            focus.jump(self, to, row.window, self.options.block)
        else
            focus.jump(self, to, row.window)
        end
    end)
end

local function rename(self, row)
    local label = row.view.label
    if common.is_default_tab_label(label) then
        label = ""
    end
    -- an empty name restores rex's placeholder
    prompt.input(self, "Rename tab", label, function(name)
        local args = { session_id = row.session, window_id = row.window, label = name }
        remotes.perform(self, row.host, { { method = "session.set_window_label", args = args } })
    end)
end

local function kill(self, row)
    if row.siblings == 0 then
        local message = "Can't kill '" .. row.label .. "': it's the session's only tab. Kill the session instead."
        prompt.notice(self, "Kill tab", message)
        return
    end
    prompt.confirm(self, "Kill tab", "Kill tab '" .. row.label .. "'?", function()
        local args = { session_id = row.session, window_id = row.window }
        local err = remotes.perform(self, row.host, { { method = "session.close_window", args = args } })
        if err then
            prompt.notice(self, "Kill tab", err)
        end
    end)
end

return {
    art = logo.rex,
    art_height = logo.HEIGHT,
    name = "tabs",
    columns = { { max_width = 24 }, {} },
    cells = function(row)
        return { row.place, row.label }
    end,
    keys = {
        {
            key = "a",
            label = "all",
            run = function(self)
                self.cache.all_sessions = not self.cache.all_sessions
                remotes.recall(self, "tabs")
            end,
        },
        { key = "m", label = "move", needs_row = true, run = move },
        { key = "r", label = "rename", needs_row = true, run = rename },
        { key = "x", label = "kill", needs_row = true, run = kill },
    },
}
