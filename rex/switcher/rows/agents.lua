-- the panes running a coding agent, with the state it reports

local panes = require("switcher.rows.panes")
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
---@return string? updated_at, string? record its id, nil for the pane's root one
---@return number? since
local function agent_status(ctx, row)
    local reported = server.terminal(ctx.server, row.session, row.block, "program_status")
    local state, updated, id = "", "", nil
    for _, record in ipairs(reported and reported.records or {}) do
        if record.app or record.effective_app then
            state, updated, id = record.state or "", record.updated_at or "", record.id
        end
    end
    -- a working agent updates constantly
    if state == "" or state == "working" or updated == "" then
        return state, ""
    end
    local since = rex.time.parse(updated)
    return state, shared.ago(math.floor(rex.time.now() - since)), updated, id, since
end

---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    return panes.list(ctx, IS_AGENT, function(row)
        local title = server.terminal(ctx.server, row.session, row.block, "title")
        row.state, row.age, row.updated_at, row.record, row.since = agent_status(ctx, row)
        -- an agent's title starts with a spinner glyph
        row.title = (title and title.title or ""):gsub("^[^%w]*", "")
        row.text = table.concat({ row.place, row.label, row.title, row.state }, " ")
    end)
end

return M
