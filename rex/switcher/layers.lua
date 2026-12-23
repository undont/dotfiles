-- the floating layers the plugin's blocks open in, and the key + action helper

local constants = require("switcher.constants")
local hosts = require("switcher.hosts")

local M = {}

---@param key? string
---@param name string
---@param title string
---@param run fun(ctx: table)
function M.action(key, name, title, run)
    rex.action({ name = name, title = title, run = run })
    if key then
        rex.bind(key, name)
    end
end

function M.active_window()
    local view = rex.session.view({})
    for _, win in ipairs(view.windows) do
        if win.window_id == view.active_window_id then
            return win
        end
    end
end

function M.is_picker(block_id)
    return rex.session.describe_block({ block_id = block_id }).block.label == constants.PICKER_LABEL
end

-- one of the switcher plugin's blocks in a floating layer. it runs on the
-- session's host, which knows the app by its own id
---@param ctx rex.Context
---@param block string its name after the plugin's
---@param bounds number[]
---@param options? table added to what every block takes: client, session, window and block
---@return table? layer nil over a picker
function M.open_block(ctx, block, bounds, options)
    if not ctx.block_id or M.is_picker(ctx.block_id) then
        return
    end
    local all = {
        client = ctx.server and hosts.app_on(ctx, ctx.server) or ctx.client_id,
        session = ctx.session_id,
        window = M.active_window().window_id,
        block = ctx.block_id,
    }
    for name, value in pairs(options or {}) do
        all[name] = value
    end
    local flavor = constants.PLUGIN .. "." .. block
    local layer, err = rex.session.new_layer({
        bounds = bounds,
        focus = true,
        layout = rex.layout.block({ flavor = flavor, label = constants.PICKER_LABEL, options = all }),
    })
    if not layer then
        rex.log("warn", flavor .. ": " .. tostring(err))
    end
    return layer
end

return M
