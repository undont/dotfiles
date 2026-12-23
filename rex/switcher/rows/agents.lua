-- the panes running a coding agent, with the state it reports

local programs = require("switcher.rows.programs")
local server = require("switcher.server")
local shared = require("switcher.rows.shared")

local M = {}

M.PROGRAMS = { "claude", "codex", "opencode", "pi" }
local IS_AGENT = {}
for _, name in ipairs(M.PROGRAMS) do
    IS_AGENT[name] = true
end

---@param ctx rows.Context
---@param row switcher.Row
---@return string state, string age how long ago a waiting agent reported it
local function agent_status(ctx, row)
    local reported = server.terminal(ctx.server, row.session, row.block, "program_status")
    local state, updated = "", ""
    for _, record in ipairs(reported and reported.records or {}) do
        if record.app or record.effective_app then
            state, updated = record.state or "", record.updated_at or ""
        end
    end
    -- a working agent updates constantly
    if state == "" or state == "working" or updated == "" then
        return state, ""
    end
    return state, shared.elapsed(math.max(0, math.floor(rex.time.now() - rex.time.parse(updated))))
end

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    return programs.list(ctx, IS_AGENT, function(row)
        local title = server.terminal(ctx.server, row.session, row.block, "title")
        row.state, row.age = agent_status(ctx, row)
        -- an agent's title starts with a spinner glyph
        row.title = (title and title.title or ""):gsub("^[^%w]*", "")
        row.text = shared.search_text(ctx, row.place, row.label, row.title, row.state)
    end)
end

return M
