-- the agent view: every pane running a coding agent, with the state it reports

local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local programs = require("switcher.programs")
local prompt = require("switcher.ui.prompt")
local rows = require("switcher.rows.agents")

local style = rex.tui.style
local GLYPHS = {
    working = { "●", "#d8a657" },
    blocked = { "◐", "#f1fa8c" }, -- waiting on you: permission, a question or auth
    done = { "✓", 2 },
    idle = { "○", "#8a8f98" },
    error = { "✗", "#c07878" },
}
local STATES = {}
for state, glyph in pairs(GLYPHS) do
    STATES[state] = style({ fg = glyph[2] })(glyph[1])
end

local LEGEND = {}
for _, state in ipairs({ "working", "blocked", "done", "idle", "error" }) do
    table.insert(LEGEND, STATES[state])
    table.insert(LEGEND, frames.DIM(" " .. state .. "  "))
end

local function new(self, row)
    local items = {}
    for _, name in ipairs(rows.PROGRAMS) do
        table.insert(items, { id = name, text = name })
    end
    prompt.choose(self, row and row.host and "New agent on " .. row.host or "New agent", items, function(program)
        programs.create(self, program, row)
    end)
end

return {
    -- the selected row's agent
    art = function(colours, row)
        return logo.program(row and row.label or rows.PROGRAMS[1], colours)
    end,
    art_height = 3,
    legend = LEGEND,
    name = "agents",
    starts_on = "block",
    list = rows.list,
    columns = { { width = 1 }, { max_width = 24 }, { max_width = 10 }, {}, { max_width = 6 } },
    cells = function(row)
        return { STATES[row.state] or " ", row.place, frames.DIM(row.label), row.title, frames.DIM(row.age) }
    end,
    keys = {
        { key = "n", label = "new", run = new },
        { key = "x", label = "kill", needs_row = true, run = programs.kill },
    },
}
