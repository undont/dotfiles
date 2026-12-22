-- the session view: every session on this server

local common = require("common")
local focus = require("plugins.focus")
local frames = require("plugins.frames")
local listing = require("plugins.listing")
local logo = require("plugins.logo")
local panes = require("plugins.panes")
local prompt = require("plugins.prompt")
local remotes = require("plugins.remotes")

---@param step integer
---@return fun(self: table, row: switcher.Row)
local function step_tab(step)
    return function(self, row)
        row.tab = (row.tab - 1 + step) % #row.windows + 1
        row.view = row.windows[row.tab]
        row.window = row.view.window_id
        row.shown_block = panes.focused(row.view, self.id, self.options.block)
        self.cache.stepped_tabs[row.session] = row.window
    end
end

local function create_here(self, name)
    for _, session in ipairs(common.sessions()) do
        if session.label == name then
            focus.jump(self, session.session_id)
            return
        end
    end
    local window = {
        layout = { block = { flavor = common.SHELL_FLAVOR, options = { cwd = os.getenv("HOME") } } },
    }
    local created, err = rex.call("session.create", { label = name, initial_windows = { window } })
    if not created then
        prompt.notice(self, "New session", tostring(err))
        return
    end
    focus.jump(self, created.session_id)
end

local function create_on(self, host, name)
    for _, session in ipairs(self.cache.remotes[host].sessions) do
        if session.text == name then
            focus.jump_to(self, { host = host, session = session.id })
            return
        end
    end
    -- without a directory the shell starts in that host's home
    local window = { layout = { block = { flavor = common.SHELL_FLAVOR } } }
    local args = { label = name, initial_windows = { window } }
    remotes.perform(self, host, { { method = "session.create", args = args, jump = true } })
end

-- on the selected row's host
local function new(self, row)
    local host = row and row.host
    prompt.input(self, host and "New session on " .. host or "New session", "", function(name)
        if name == "" then
            return
        end
        if host then
            create_on(self, host, name)
        else
            create_here(self, name)
        end
    end)
end

-- the most recently viewed session that isn't session_id
---@param session_id string
---@return string?
local function other_session(session_id)
    local sessions = common.sort_recent(common.sessions(), "session", function(session)
        return session.session_id
    end)
    for _, session in ipairs(sessions) do
        if session.session_id ~= session_id then
            return session.session_id
        end
    end
end

local function kill(self, row)
    local calls = { { method = "session.destroy", args = { session_id = row.session } } }
    if row.host then
        remotes.perform(self, row.host, calls)
        return
    end
    -- this block is in the origin session, so killing that ends it too
    if row.session == self.options.session then
        self.cache.closed = true
        focus.select(self, other_session(row.session))
    end
    local err = remotes.perform(self, nil, calls)
    if err then
        prompt.notice(self, "Kill session", err)
    end
end

local function ask_kill(self, row)
    local others = other_session(row.session) ~= nil
    if row.host then
        others = #self.cache.remotes[row.host].sessions > 1
    end
    if not others then
        prompt.notice(self, "Kill session", "Can't kill " .. listing.where(row) .. ": it's the only session there.")
        return
    end
    prompt.confirm(self, "Kill session", "Kill session " .. listing.where(row) .. "?", function()
        kill(self, row)
    end)
end

local function rename(self, row)
    prompt.input(self, "Rename session", row.label, function(name)
        if name ~= "" then
            local args = { session_id = row.session, label = name }
            remotes.perform(self, row.host, { { method = "session.set_label", args = args } })
        end
    end)
end

return {
    art = logo.rex,
    art_height = logo.HEIGHT,
    name = "sessions",
    columns = { { max_width = 40 }, {} },
    cells = function(row)
        local position = #row.windows == 1 and "1 tab" or string.format("tab %d/%d", row.tab, #row.windows)
        return { row.place, frames.DIM(position) }
    end,
    keys = {
        { key = "h", hint = "h/l", label = "tab", needs_row = true, run = step_tab(-1) },
        { key = "l", needs_row = true, run = step_tab(1) },
        { key = "left", needs_row = true, run = step_tab(-1) },
        { key = "right", needs_row = true, run = step_tab(1) },
        { key = "n", label = "new", run = new },
        { key = "r", label = "rename", needs_row = true, run = rename },
        { key = "x", label = "kill", needs_row = true, run = ask_kill },
    },
}
