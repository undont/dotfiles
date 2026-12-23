-- the tab view: this session's tabs, or every session's on every host

local focus = require("switcher.focus")
local kills = require("switcher.kills")
local logo = require("switcher.ui.logo")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local rows = require("switcher.rows.tabs")
local server = require("switcher.server")

local function move(self, row)
    if row.siblings == 0 then
        prompt.notice(self, "Move tab", "Can't move '" .. row.label .. "': it's the session's only tab.")
        return
    end
    local sessions = remotes.sessions(self, row.host, "Move tab")
    if not sessions then
        return
    end
    local targets = {}
    for _, session in ipairs(sessions) do
        if session.id ~= row.session then
            table.insert(targets, session)
        end
    end
    if #targets == 0 then
        prompt.notice(self, "Move tab", "Can't move '" .. row.label .. "': there's no other session.")
        return
    end
    prompt.choose(self, "Move '" .. row.label .. "' to", targets, function(to)
        local moved = remotes.perform(self, row.host, "Move tab", {
            { method = "session.attach", args = { session_id = to } },
            {
                method = "session.transfer_window",
                args = { session_id = row.session, window_id = row.window, to_session_id = to },
            },
        })
        if not moved then
            return
        end
        -- the pane this was opened over moved too when it's in that tab
        local block = row.window == self.options.window and self.options.block or nil
        focus.jump_to(self, { host = row.host, session = to, window = row.window, block = block })
    end)
end

local function rename(self, row)
    local label = row.view.label
    if server.is_default_tab_label(label) then
        label = ""
    end
    -- an empty name restores rex's placeholder
    prompt.input(self, "Rename tab", label, function(name)
        local args = { session_id = row.session, window_id = row.window, label = name }
        remotes.perform(self, row.host, "Rename tab", { { method = "session.set_window_label", args = args } })
    end)
end

return {
    art = logo.rex,
    art_height = logo.HEIGHT,
    name = "tabs",
    starts_on = "window",
    list = rows.list,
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
        { key = "x", label = "kill", needs_row = true, run = kills.tab },
    },
}
