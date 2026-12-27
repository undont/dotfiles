-- each session's running commands, then its recently finished ones, from the host's
-- own records

local shared = require("switcher.rows.shared")

local M = {}

---@param process table
---@return string
local function age(process)
    if not process.seconds then
        return ""
    end
    return process.type == "run" and shared.elapsed(process.seconds) or shared.ago(process.seconds)
end

-- a host without the action has none
---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    local reply = ctx.server.call("client.action", { action = "switcher_list_processes" })
    local by_session = {}
    for _, process in ipairs(reply and reply.result or {}) do
        by_session[process.session] = by_session[process.session] or {}
        table.insert(by_session[process.session], {
            id = string.format("%s %d", process.block, process.epoch),
            host = ctx.host,
            label = process.label,
            place = process.place,
            session = process.session,
            window = process.window.window_id,
            block = process.block,
            view = process.window,
            shown_block = process.block,
            type = process.type,
            state = process.state,
            epoch = process.epoch,
            exit = process.exit,
            age = age(process),
            since = process.epoch > 0 and process.epoch or os.time() - (process.seconds or 0),
            text = table.concat({ process.place, process.label, process.state }, " "),
        })
    end
    local rows = {}
    for _, session in ipairs(shared.sessions(ctx)) do
        for _, row in ipairs(by_session[session.session_id] or {}) do
            table.insert(rows, row)
        end
    end
    return rows
end

return M
