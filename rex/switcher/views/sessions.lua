-- the session view: every session on this server

local constants = require("switcher.constants")
local dirs = require("switcher.projects.dirs")
local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local kills = require("switcher.kills")
local logo = require("switcher.ui.logo")
local pins = require("switcher.pins.saved")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local rows = require("switcher.rows.sessions")
local server = require("switcher.server")

---@param step integer
---@return fun(self: table, row: switcher.Row)
local function step_tab(step)
    return function(self, row)
        row.tab = (row.tab - 1 + step) % #row.windows + 1
        row.view = row.windows[row.tab]
        row.window = row.view.window_id
        row.shown_block = server.focused(row.view, self.id, self.options.block)
        self.cache.stepped_tabs[row.session] = row.window
    end
end

-- goes to the session with that name if there is one. rex names it when name is nil
---@param self table
---@param host? string
---@param title string a notice's
---@param name? string
---@param dir? string that host's home when nil
local function create(self, host, title, name, dir)
    local sessions = remotes.sessions(self, host, title)
    if not sessions then
        return
    end
    for _, session in ipairs(sessions) do
        if session.text == name then
            focus.jump_to(self, { host = host, session = session.id })
            return
        end
    end
    -- another host's shell starts in its home without one
    if not dir and not host then
        dir = os.getenv("HOME")
    end
    local options = dir and { cwd = dir } or nil
    local window = { layout = { block = { flavor = constants.SHELL, options = options } } }
    local args = { label = name, initial_windows = { window } }
    remotes.perform(self, host, title, { { method = "session.create", args = args, jump = true } })
end

-- on the selected row's host
local function new(self, row)
    local host = row and row.host
    local title = host and "New session on " .. host or "New session"
    prompt.input(self, title, "", function(name)
        create(self, host, title, name ~= "" and name or nil)
    end)
end

-- one shell in a project dir picked from the selected row's host
local function new_in_dir(self, row)
    local host = row and row.host
    local title = host and "New session in a dir on " .. host or "New session in a dir"
    if not remotes.sessions(self, host, title) then
        return
    end
    local by_host = self.options.project_dirs or {}
    local extra = by_host[host or self.options.host or constants.THIS_MACHINE] or {}
    local call = { method = "client.action", args = { action = "switcher_list_project_dirs", args = { extra = extra } } }
    remotes.ask(self, host, title, "Listing project dirs.", call, function(reply)
        local home, items = reply.result.home, {}
        for i, dir in ipairs(reply.result.dirs or {}) do
            items[i] = { id = dir, text = dirs.short(dir, home), name = dir:match("[^/]*$") }
        end
        if #items == 0 then
            prompt.notice(self, title, "There are no project dirs. PROJECT_DIRS sets where to look.")
            return
        end
        prompt.search(self, title, items, function(dir)
            local record = { action = "switcher_record_project_dir", args = { dir = dir } }
            if remotes.perform(self, host, title, { { method = "client.action", args = record } }) then
                create(self, host, title, dirs.session_name(dir), dir)
            end
        end)
    end)
end

local function rename(self, row)
    prompt.input(self, "Rename session", row.label, function(name)
        if name ~= "" then
            local args = { session_id = row.session, label = name }
            remotes.perform(self, row.host, "Rename session", { { method = "session.set_label", args = args } })
        end
    end)
end

---@param self table
---@param row switcher.Row
---@return string
local function host_of(self, row)
    return row.host or self.options.host or constants.THIS_MACHINE
end

---@param slot string
---@return fun(self: table, row: switcher.Row)
local function pin(slot)
    return function(self, row)
        local pinned = { host = host_of(self, row), session = row.session, label = row.label }
        local changed = pins.toggle(self.cache.pins, slot, pinned)
        local home = self.options.host or constants.THIS_MACHINE
        local app = home ~= constants.THIS_MACHINE and constants.THIS_MACHINE or nil
        local call = { method = "client.action", args = { action = "switcher_save_pins", args = { pins = changed } } }
        if remotes.perform(self, app, "Pin session", { call }) then
            self.cache.pins = changed
        end
    end
end

local view = {
    art = logo.rex,
    name = "sessions",
    starts_on = "session",
    list = rows.list,
    columns = { { width = 1 }, { max_width = 40 }, {} },
    new = new,
    cells = function(row, self)
        if row.is_empty then
            return { "", frames.DIM("no sessions"), "" }
        end
        local position = #row.windows == 1 and "1 tab" or string.format("tab %d/%d", row.tab, #row.windows)
        local slot = pins.slot_of(self.cache.pins, host_of(self, row), row.session)
        return { frames.ACCENT(slot or ""), row.place, frames.DIM(position) }
    end,
    keys = {
        { key = "[", hint = "[/]", label = "tab", needs_row = true, run = step_tab(-1) },
        { key = "]", needs_row = true, run = step_tab(1) },
        { key = "n", label = "new", run = new },
        { key = "N", label = "new in dir", run = new_in_dir },
        { key = "r", label = "rename", needs_row = true, run = rename },
        { key = "x", label = "kill", needs_row = true, run = kills.session },
    },
}

for slot = 1, pins.SLOTS do
    local first = slot == 1
    table.insert(view.keys, {
        key = tostring(slot),
        hint = first and "1-" .. pins.SLOTS or nil,
        label = first and "pin" or nil,
        needs_row = true,
        run = pin(tostring(slot)),
    })
end

return view
