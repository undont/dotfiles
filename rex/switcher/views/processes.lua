-- the process view: commands running in every pane, then the last hour's
-- finished ones

local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local listing = require("switcher.listing")
local logo = require("switcher.ui.logo")
local procs = require("switcher.processes.records")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")

local STATES, LEGEND = {}, {}
for _, state in ipairs({ "running", "done", "failed", "stopped" }) do
    local glyph = procs.GLYPHS[state]
    STATES[state] = rex.tui.style({ fg = glyph[2] })(glyph[1])
    table.insert(LEGEND, STATES[state])
    table.insert(LEGEND, frames.DIM(" " .. state .. "  "))
end

-- runs one of processes/actions.lua's actions on the row's host
---@param self table
---@param row switcher.Row
---@param action string
---@return boolean
local function act(self, row, action)
    local args = { type = row.type, session = row.session, block = row.block, epoch = row.epoch }
    local call = { method = "client.action", args = { action = action, args = args } }
    local err = remotes.perform(self, row.host, { call })
    if err then
        prompt.notice(self, row.label, tostring(err))
    end
    return err == nil
end

-- a stopped command stays listed, as finished
---@param self table
---@param row switcher.Row
---@param verb string
---@param action string
local function ask(self, row, verb, action)
    local message = string.format("%s '%s' in %s?", verb, row.label, listing.where(row))
    prompt.confirm(self, verb .. " process", message, function()
        act(self, row, action)
    end)
end

local function dismiss(self, row)
    if row.type == "done" then
        act(self, row, "dismiss_process")
    else
        ask(self, row, "Stop", "dismiss_process")
    end
end

local function kill(self, row)
    if row.type == "run" then
        ask(self, row, "Kill", "kill_process")
    end
end

-- the notice is drawn before the call, which blocks until the command exits. on
-- another host the call is only queued, so the hub's next list closes it
local function restart(self, row)
    local message = string.format("Restart '%s' in %s?", row.label, listing.where(row))
    prompt.confirm(self, "Restart process", message, function()
        prompt.notice(self, "Restart process", "Waiting for '" .. row.label .. "' to exit.")
        self.cache.prompt.waiting_on = row.host
        self:after(0, function()
            if act(self, row, "restart_process") and not row.host then
                self.cache.prompt = nil
            end
            self:redraw()
        end)
    end)
end

-- restarts a running command, or types a finished one at its pane's prompt and
-- goes there
local function rerun(self, row)
    if row.type == "run" then
        restart(self, row)
    elseif act(self, row, "rerun_process") then
        focus.jump_to(self, row)
    end
end

return {
    name = "processes",
    art = logo.rex,
    art_height = logo.HEIGHT,
    legend = LEGEND,
    columns = { { width = 1 }, { max_width = 24 }, {}, { max_width = 10 } },
    cells = function(row)
        local age = row.type == "run" and row.age or row.age .. " ago"
        return { STATES[row.state], row.place, row.label, frames.DIM(age) }
    end,
    keys = {
        { key = "r", label = "rerun", needs_row = true, run = rerun },
        { key = "x", label = "stop/clear", needs_row = true, run = dismiss },
        { key = "shift+x", hint = "X", label = "kill", needs_row = true, run = kill },
    },
}
