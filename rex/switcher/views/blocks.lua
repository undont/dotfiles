-- the blocks view: every pane, under its session. m and r act on the pane's tab

local constants = require("switcher.constants")
local frames = require("switcher.ui.frames")
local kills = require("switcher.kills")
local logo = require("switcher.ui.logo")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local rows = require("switcher.rows.blocks")
local server = require("switcher.server")

-- the move list's last item, among session ids
local NEW = "new"

-- a shell in a new tab of the row's session, in the row's directory
local function new(self, row)
    local options = row.directory and { cwd = row.directory } or nil
    local args = { session_id = row.session, layout = { block = { flavor = constants.SHELL, options = options } } }
    remotes.perform(self, row.host, "New block", { { method = "session.new_window", args = args, jump = true } })
end

---@param self table
---@param row switcher.Row
---@param to? string a new session when nil
---@param name? string a new session's
local function move_to(self, row, to, name)
    local tab = { session = row.session, window = row.window, block = row.block, to = to, name = name }
    remotes.perform(self, row.host, "Move tab", { { move = tab, jump = true } })
end

-- to the session with that name if there is one
---@param self table
---@param row switcher.Row
---@param sessions { id: string, text: string }[]
local function move_to_named(self, row, sessions)
    prompt.input(self, "Move '" .. row.label .. "'s tab to new session", "", function(name)
        for _, session in ipairs(sessions) do
            if session.text == name then
                if session.id == row.session then
                    prompt.notice(self, "Move tab", "'" .. row.label .. "' is already in '" .. name .. "'.")
                else
                    move_to(self, row, session.id)
                end
                return
            end
        end
        move_to(self, row, nil, name)
    end)
end

local function move(self, row)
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
    table.insert(targets, { id = NEW, text = "+ new session" })
    prompt.choose(self, "Move '" .. row.label .. "'s tab to", targets, function(to)
        if to == NEW then
            move_to_named(self, row, sessions)
        else
            move_to(self, row, to)
        end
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
