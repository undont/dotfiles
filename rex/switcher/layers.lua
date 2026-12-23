-- the floating layers blocks open in, and the key + action helper

local constants = require("switcher.constants")
local hosts = require("switcher.hosts")

local M = {}

---@param key? string|string[]
---@param name string
---@param title string
---@param run fun(ctx: table)
function M.action(key, name, title, run)
    rex.action({ name = name, title = title, run = run })
    local keys = type(key) == "table" and key or { key }
    for _, each in ipairs(keys) do
        rex.bind(each, name)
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

-- the block the key was pressed in. describe_block has it too, but sends the block's
-- whole api with it, which is slow over a session on another host
---@param ctx rex.Context
---@return rex.ViewBlock?, rex.Window?
function M.pressed_block(ctx)
    local window = M.active_window()
    for _, layer in ipairs(window and window.layers or {}) do
        for _, block in ipairs(layer.blocks) do
            if block.block_id == ctx.block_id then
                return block, window
            end
        end
    end
end

-- a block in a floating layer. it runs on the
-- session's host, which knows the app by its own id
---@param ctx rex.Context
---@param window rex.Window
---@param flavor string
---@param bounds number[]
---@param options? table added to what every block takes: client, session, window and block
---@return table? layer
function M.open_in(ctx, window, flavor, bounds, options)
    local all = {
        client = ctx.server and hosts.app_on(ctx, ctx.server) or ctx.client_id,
        session = ctx.session_id,
        window = window.window_id,
        block = ctx.block_id,
    }
    for name, value in pairs(options or {}) do
        all[name] = value
    end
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

-- open_in the window the key was pressed in, or nothing over a picker
---@param ctx rex.Context
---@param flavor string
---@param bounds number[]
---@param options? table
---@return table? layer
function M.open_block(ctx, flavor, bounds, options)
    local pressed, window = M.pressed_block(ctx)
    if pressed and window and pressed.label ~= constants.PICKER_LABEL then
        return M.open_in(ctx, window, flavor, bounds, options)
    end
end

return M
