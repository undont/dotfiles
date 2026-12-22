-- the process view: commands running in every pane, then the last hour's
-- finished ones

local focus = require("plugins.focus")
local frames = require("plugins.frames")
local listing = require("plugins.listing")
local procs = require("procs")
local prompt = require("plugins.prompt")
local remotes = require("plugins.remotes")

local STATES, LEGEND = {}, {}
for _, state in ipairs({ "running", "done", "failed", "stopped" }) do
    local glyph = procs.GLYPHS[state]
    STATES[state] = rex.tui.style({ fg = glyph[2] })(glyph[1])
    table.insert(LEGEND, STATES[state])
    table.insert(LEGEND, frames.DIM(" " .. state .. "  "))
end

-- runs one of lua/processes.lua's actions on the row's host
---@param self table
---@param row switcher.Row
---@param action string
---@param mode? string
---@return boolean
local function act(self, row, action, mode)
    local args = { type = row.type, session = row.session, block = row.block, epoch = row.epoch, mode = mode }
    local call = { method = "client.action", args = { action = action, args = args } }
    local err = remotes.perform(self, row.host, { call })
    if err then
        prompt.notice(self, row.label, tostring(err))
    end
    return err == nil
end

local function dismiss(self, row)
    if row.type == "done" then
        act(self, row, "dismiss_process")
        return
    end
    prompt.confirm(self, "Stop process", string.format("Stop '%s' in %s?", row.label, listing.where(row)), function()
        act(self, row, "dismiss_process")
    end)
end

-- types the finished command into its pane, or runs it, and goes there
---@param mode? "exec"
---@return fun(self: table, row: switcher.Row)
local function rerun(mode)
    return function(self, row)
        if row.type == "done" and act(self, row, "rerun_process", mode) then
            focus.jump_to(self, row)
        end
    end
end

return {
    name = "processes",
    art = function()
        return {}
    end,
    art_height = 0,
    legend = LEGEND,
    columns = { { width = 1 }, { max_width = 24 }, {}, { max_width = 10 } },
    cells = function(row)
        local age = row.type == "run" and row.age or row.age .. " ago"
        return { STATES[row.state], row.place, row.label, frames.DIM(age) }
    end,
    keys = {
        { key = "r", hint = "r/R", label = "rerun", needs_row = true, run = rerun() },
        { key = "shift+r", needs_row = true, run = rerun("exec") },
        { key = "x", label = "stop/clear", needs_row = true, run = dismiss },
    },
}
