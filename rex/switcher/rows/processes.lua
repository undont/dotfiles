-- running commands, then recently finished ones, from the host's own records

local shared = require("switcher.rows.shared")

local M = {}

-- a host without the action has none
---@param ctx rows.Context
---@return switcher.Row[]
function M.list(ctx)
    local reply = ctx.server.call("client.action", { action = "switcher_list_processes" })
    local rows = {}
    for _, process in ipairs(reply and reply.result or {}) do
        table.insert(rows, {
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
            age = process.seconds and shared.elapsed(process.seconds) or "",
            text = shared.search_text(ctx, process.place, process.label, process.state),
        })
    end
    return rows
end

return M
