-- the agent view: every pane running a coding agent, with the state it reports

local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local programs = require("switcher.programs")
local prompt = require("switcher.ui.prompt")
local rows = require("switcher.rows.agents")
local seen = require("switcher.seen")
local shared = require("switcher.rows.shared")

local style = rex.tui.style

local ICONS = {
    claude = style({ fg = "#d77757" })("✻"),
    codex = style({ bold = true })("⬡"),
    opencode = style({ fg = 6 })("▣"),
    pi = style({ fg = "#e48a7a" })("π"),
}
local UNREAD = frames.ACCENT("•")
local LABELS = { blocked = "Blocked", error = "Failed", done = "Done", idle = "Idle" }
local PILL = style({ bg = { light = 252, dark = 240 }, bold = true })

-- worded as in rex's own activity list
---@param row switcher.Row
---@param by_priority boolean
---@return string, rex.Style
local function status(row, by_priority)
    local style_of = row.state == "error" and frames.ERROR or frames.DIM
    if by_priority or not LABELS[row.state] then
        return row.age, style_of
    elseif row.state == "blocked" then
        return " Blocked ", PILL
    end
    return LABELS[row.state] .. " " .. row.age, style_of
end

local function new(self, row)
    local items = {}
    for _, name in ipairs(rows.PROGRAMS) do
        table.insert(items, { id = name, text = name })
    end
    local title = "New agent"
    if row then
        title = title .. " in " .. row.place:match("^(.*):") .. (row.host and " on " .. row.host or "")
    end
    prompt.choose(self, title, items, function(program)
        programs.create(self, program, row)
    end)
end

return {
    -- the selected row's agent
    art = function(colours, row)
        if not row then
            return logo.rex(colours)
        end
        return logo.program(row.label, colours)
    end,
    name = "agents",
    starts_on = "block",
    by_session = true,
    priorities = {
        { title = "Blocked", states = { "blocked" } },
        { title = "Failed", states = { "error" } },
        { title = "Working", states = { "working" } },
        { title = "Done", states = { "done", "idle" } },
    },
    list = rows.list,
    shows_unread = true,
    icon = function(row, self)
        return { ICONS[row.label], seen.is_unread(self.cache.seen, row) and UNREAD or " " }
    end,
    title = function(row)
        return row.title
    end,
    status = status,
    counts = {
        { text = "blocked", style = frames.BRIGHT, matches = shared.in_state("blocked") },
        { text = "failed", style = frames.ERROR, matches = shared.in_state("error") },
        { text = "working", matches = shared.in_state("working") },
        {
            text = "unread",
            matches = function(row, self)
                return seen.is_unread(self.cache.seen, row)
            end,
        },
    },
    animates = function(row)
        return row.state == "working"
    end,
    keys = {
        { key = "n", label = "new", run = new },
        { key = "x", label = "kill", needs_row = true, run = programs.kill },
    },
}
