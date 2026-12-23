-- the blocks view: every pane, under its session. m and r act on the pane's tab

local constants = require("switcher.constants")
local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local kills = require("switcher.kills")
local logo = require("switcher.ui.logo")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local rows = require("switcher.rows.blocks")
local server = require("switcher.server")

-- a shell in a new tab of the row's session, in the row's directory
local function new(self, row)
    local options = row.directory and { cwd = row.directory } or nil
    local args = { session_id = row.session, layout = { block = { flavor = constants.SHELL, options = options } } }
    remotes.perform(self, row.host, "New block", { { method = "session.new_window", args = args, jump = true } })
end

local function move(self, row)
    if row.siblings == 0 then
        prompt.notice(self, "Move tab", "Can't move '" .. row.label .. "': its tab is the session's only one.")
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
    prompt.choose(self, "Move '" .. row.label .. "'s tab to", targets, function(to)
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
        focus.jump_to(self, { host = row.host, session = to, window = row.window, block = row.block })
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
    name = "blocks",
    starts_on = "block",
    by_session = true,
    list = rows.list,
    columns = { { max_width = 12 }, {} },
    cells = function(row)
        return { frames.DIM(row.program), row.title }
    end,
    keys = {
        { key = "n", label = "new", needs_row = true, run = new },
        { key = "m", label = "move tab", needs_row = true, run = move },
        { key = "r", label = "rename tab", needs_row = true, run = rename },
        { key = "x", label = "kill", needs_row = true, run = kills.pane },
    },
}
