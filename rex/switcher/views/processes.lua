-- the process view: each session's running commands, then the last hour's finished ones

local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local rows = require("switcher.rows.processes")
local shared = require("switcher.rows.shared")

local LABELS = { failed = "Failed", done = "Done", stopped = "Stopped" }

---@param row switcher.Row
---@param by_priority boolean
---@return string, rex.Style
local function status(row, by_priority)
    if row.state == "running" then
        return row.age, frames.DIM
    end
    local label = by_priority and "" or LABELS[row.state] .. " "
    if row.state == "failed" then
        -- a host with an older config sends no exit code
        return label .. (row.exit and row.exit .. " · " or "") .. row.age, frames.ERROR
    end
    return label .. row.age, frames.DIM
end

-- runs one of processes/actions.lua's actions on the row's host
---@param self table
---@param row switcher.Row
---@param action "dismiss"|"kill"|"restart"|"rerun"
---@return boolean
local function act(self, row, action)
    local args = { type = row.type, session = row.session, block = row.block, epoch = row.epoch }
    local call = { method = "client.action", args = { action = "switcher_" .. action .. "_process", args = args } }
    return remotes.perform(self, row.host, row.label, { call })
end

-- a stopped command stays listed, as finished
---@param self table
---@param row switcher.Row
---@param verb string
---@param action string
local function ask(self, row, verb, action)
    local message = string.format("%s '%s' in %s?", verb, row.label, shared.where(row))
    prompt.confirm(self, message, function()
        act(self, row, action)
    end)
end

local function dismiss(self, row)
    if row.type == "done" then
        act(self, row, "dismiss")
    else
        ask(self, row, "Stop", "dismiss")
    end
end

local function kill(self, row)
    if row.type == "run" then
        ask(self, row, "Kill", "kill")
    end
end

-- the notice is drawn before the call, which blocks until the command exits. on
-- another host the call is only queued, so the hub's next list closes it
local function restart(self, row)
    local message = string.format("Restart '%s' in %s?", row.label, shared.where(row))
    prompt.confirm(self, message, function()
        prompt.notice(self, "Restart process", "Waiting for '" .. row.label .. "' to exit.")
        self.cache.prompt.waiting_on = row.host
        self:after(0, function()
            if act(self, row, "restart") and not row.host then
                self.cache.prompt = nil
            end
            self:redraw()
        end)
    end)
end

-- restarts a running command, or runs a finished one again and goes to its pane
local function rerun(self, row)
    if row.type == "run" then
        restart(self, row)
    elseif act(self, row, "rerun") then
        focus.jump_to(self, row)
    end
end

return {
    name = "processes",
    starts_on = "block",
    by_session = true,
    priorities = {
        { title = "Failed", states = { "failed" } },
        { title = "Running", states = { "running" } },
        { title = "Done", states = { "done" } },
        { title = "Stopped", states = { "stopped" } },
    },
    list = rows.list,
    art = logo.rex,
    title = function(row)
        return row.label
    end,
    status = status,
    counts = {
        { text = "failed", style = frames.ERROR, matches = shared.in_state("failed") },
        { text = "running", matches = shared.in_state("running") },
    },
    animates = function(row)
        return row.state == "running"
    end,
    keys = {
        { key = "r", label = "rerun", needs_row = true, run = rerun },
        { key = "x", label = "stop/clear", needs_row = true, run = dismiss },
        { key = "X", label = "kill", needs_row = true, run = kill },
    },
}
