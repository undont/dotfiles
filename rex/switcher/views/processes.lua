-- the process view: commands running in every pane, then the last hour's
-- finished ones

local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")
local rows = require("switcher.rows.processes")
local shared = require("switcher.rows.shared")

local GLYPHS = {
    running = { "●", "#d8a657" },
    done = { "✓", "#7aab88" },
    failed = { "✗", "#c07878" },
    stopped = { "⊘", "#8a8f98" },
}
local STATES, LEGEND = {}, {}
for _, state in ipairs({ "running", "done", "failed", "stopped" }) do
    local glyph = GLYPHS[state]
    STATES[state] = rex.tui.style({ fg = glyph[2] })(glyph[1])
    table.insert(LEGEND, STATES[state])
    table.insert(LEGEND, frames.DIM(" " .. state .. "  "))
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
    prompt.confirm(self, verb .. " process", message, function()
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
    prompt.confirm(self, "Restart process", message, function()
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

-- restarts a running command, or types a finished one at its pane's prompt and
-- goes there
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
    list = rows.list,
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
