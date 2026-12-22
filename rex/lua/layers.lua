-- floating layers that run the scripts in bash/, the view lookups they need,
-- and the key + action helper

local hosts = require("hosts")

local M = {}

M.PICKER_LABEL = "picker"

---@param key string
---@param name string
---@param title string
---@param run fun(ctx: table)
function M.action(key, name, title, run)
    rex.action({ name = name, title = title, run = run })
    rex.bind(key, name)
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
    return rex.session.describe_block({ block_id = block_id }).block.label == M.PICKER_LABEL
end

-- the { x, y, w, h } a tiled block fills in its window, or nil for a floating one
function M.block_rect(win, block_id)
    local function find(node)
        if node.block_id == block_id then
            return node.rect
        end
        if not node.split then
            return nil
        end
        return find(node.split.before) or find(node.split.after)
    end
    for _, layer in ipairs(win.layers) do
        if layer.kind == "tiled" then
            return find(layer.layout)
        end
    end
end

-- the rect a pane fills: the whole window when it's zoomed
function M.pane_rect(win, block_id)
    if win.zoomed_block_id == block_id then
        return { 0, 0, 1, 1 }
    end
    return M.block_rect(win, block_id)
end

-- popup sizes the app gave before, one "key columns rows" line each. the app
-- sizes a layer from pixels, so the size is learned here, not computed;
-- wait_for_resize in bash/_lib.sh reports it through save_popup_size
-- (lua/app-actions.lua), on the home server even when the popup is on another host
M.POPUP_SIZES = (os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")) .. "/rex/popup-sizes"

-- the popup's bounds and its window's size in cells, read from the origin
-- block's size and the fraction of the window it fills
---@return string|nil
local function popup_size_key(ctx, win, bounds)
    if not ctx.block_id then
        return nil
    end
    local rect = M.pane_rect(win, ctx.block_id)
    if not rect then
        return nil
    end
    local ok, size = pcall(rex.block.call, "com.superlogical.terminal", "size", {
        session_id = ctx.session_id,
        block_id = ctx.block_id,
    })
    if not ok or not size then
        return nil
    end
    local columns = math.floor(size.columns / rect[3] + 0.5)
    local rows = math.floor(size.rows / rect[4] + 0.5)
    return string.format("%dx%d@%gx%g", columns, rows, bounds[3], bounds[4])
end

-- the cached size for key, else an estimate scaled from the entry with the same
-- bounds whose window size is nearest
---@param key? string
---@return integer|nil columns, integer|nil rows, boolean|nil estimated
local function cached_popup_size(key)
    if not key then
        return nil
    end
    local columns, rows, bounds = key:match("^(%d+)x(%d+)@(%S+)$")
    columns, rows = tonumber(columns), tonumber(rows)
    local f = io.open(M.POPUP_SIZES, "r")
    if not f then
        return nil
    end
    local nearest, nearest_distance
    for line in f:lines() do
        local k, popup_columns, popup_rows = line:match("^(%S+) (%d+) (%d+)$")
        if k == key then
            f:close()
            return tonumber(popup_columns), tonumber(popup_rows), false
        end
        local window_columns, window_rows, k_bounds = (k or ""):match("^(%d+)x(%d+)@(%S+)$")
        if k_bounds == bounds then
            window_columns, window_rows = tonumber(window_columns), tonumber(window_rows)
            local distance = math.abs(window_columns - columns) + math.abs(window_rows - rows)
            if not nearest_distance or distance < nearest_distance then
                nearest_distance = distance
                nearest = {
                    column_scale = tonumber(popup_columns) / window_columns,
                    row_scale = tonumber(popup_rows) / window_rows,
                }
            end
        end
    end
    f:close()
    if not nearest then
        return nil
    end
    return math.floor(columns * nearest.column_scale + 0.5), math.floor(rows * nearest.row_scale + 0.5), true
end

-- a script in a floating layer, which closes when the script exits
---@param ctx table
---@param script string
---@param bounds number[] { x, y, w, h } fractions of the window
---@param args? string[] passed after the client, session and block ids
function M.open(ctx, script, bounds, args)
    -- a key pressed inside a picker would open another one over it
    if ctx.block_id and M.is_picker(ctx.block_id) then
        return
    end
    local win = M.active_window()
    -- the pickers sort by the visits recent.lua logs
    hosts.start_recent()
    -- the layer's terminal runs on the session's host, which may not be the one
    -- running this action, so its own shell resolves $HOME
    local command = {
        "/bin/sh",
        "-c",
        'exec "$HOME/.config/rex/bash/$0" "$@"',
        script,
        ctx.client_id,
        ctx.session_id,
        ctx.block_id or "",
    }
    for _, arg in ipairs(args or {}) do
        table.insert(command, arg)
    end
    -- the script matches the label to the app's client on the session's host
    local env = { "/usr/bin/env", "PICK_CLIENT_LABEL=" .. hosts.client_label(ctx.client_id) }
    -- a client id from this server is valid on the popup's host when it's this one
    if not ctx.server then
        table.insert(env, "PICK_CLIENT_SAME_HOST=1")
    end
    local key = popup_size_key(ctx, win, bounds)
    if key then
        table.insert(env, "PICK_SIZE_KEY=" .. key)
    end
    local columns, rows, estimated = cached_popup_size(key)
    if estimated then
        table.insert(env, "PICK_SIZE_ESTIMATED=1")
    end
    for i, arg in ipairs(env) do
        table.insert(command, i, arg)
    end
    local layer = rex.session.new_layer({
        bounds = bounds,
        focus = true,
        layout = rex.layout.block({
            flavor = "com.superlogical.terminal.shell",
            label = M.PICKER_LABEL,
            options = { command = command },
        }),
    })
    -- sized before the script reads it, so wait_for_resize returns at once
    if columns and layer and layer.block_ids then
        pcall(rex.block.call, "com.superlogical.terminal", "resize", {
            session_id = ctx.session_id,
            block_id = layer.block_ids[1],
            columns = columns,
            rows = rows,
        })
    end
end

-- one of the switcher plugin's blocks in a floating layer. it runs on the
-- session's host, which knows the app by its own id
---@param ctx rex.Context
---@param block string its name after com.dotfiles.switcher.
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
    local flavor = "com.dotfiles.switcher." .. block
    local layer, err = rex.session.new_layer({
        bounds = bounds,
        focus = true,
        layout = rex.layout.block({ flavor = flavor, label = M.PICKER_LABEL, options = all }),
    })
    if not layer then
        rex.log("warn", flavor .. ": " .. tostring(err))
    end
    return layer
end

-- an action opening a script in a centred floating layer
---@param script string
---@param size number|number[] fraction of the window, or { width, height }
---@param args? string[]
---@return fun(ctx: table)
function M.picker(script, size, args)
    local w, h = size, size
    if type(size) == "table" then
        w, h = size[1], size[2]
    end
    return function(ctx)
        M.open(ctx, script, { (1 - w) / 2, (1 - h) / 2, w, h }, args)
    end
end

return M
