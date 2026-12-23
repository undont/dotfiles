-- a server's sessions, tabs and panes. no rex.tui here: hub.lua runs this too

local common = require("switcher.common")
local terminal = require("switcher.terminal")

local M = {}

---@param server servers.Server
---@return table[]
function M.sessions(server)
    local list = server.call("session.list", {})
    return list and list.sessions or {}
end

-- the most recently viewed session that isn't session_id, on this server
---@param session_id string
---@return string?
function M.other_session(session_id)
    local sessions = common.sort_recent(common.sessions(), "session", function(session)
        return session.session_id
    end)
    for _, session in ipairs(sessions) do
        if session.session_id ~= session_id then
            return session.session_id
        end
    end
end

---@param server servers.Server
---@param session_id string
---@return rex.View?
function M.attach(server, session_id)
    local attached = server.call("session.attach", { session_id = session_id })
    local view = attached and attached.view
    if view then
        -- absent on a session whose last tab has closed
        view.windows = view.windows or {}
    end
    return view
end

-- the tiled terminals in layout order; a pane's index counts every tiled block
---@param window rex.Window
---@return { block: string, index: integer }[]
function M.terminals(window)
    local is_terminal = {}
    for _, layer in ipairs(window.layers) do
        for _, block in ipairs(layer.blocks) do
            is_terminal[block.block_id] = block.creator_name == common.TERMINAL
        end
    end
    local found = {}
    local layout = common.tiled_layout(window)
    for i, block_id in ipairs(layout and common.layout_blocks(layout) or {}) do
        if is_terminal[block_id] then
            table.insert(found, { block = block_id, index = i })
        end
    end
    return found
end

-- the window's focused pane; the switcher's own focus counts as the pane it
-- was opened over
---@param window rex.Window
---@param switcher string the switcher's block id
---@param origin? string
---@return string?
function M.focused(window, switcher, origin)
    if window.focused_block_id == switcher then
        return origin
    end
    return window.focused_block_id
end

---@param server servers.Server
---@param session_id string
---@param block_id string
---@return table? foreground, string? home
function M.foreground(server, session_id, block_id)
    local process = terminal(server, session_id, block_id, "process")
    if not process then
        return nil
    end
    return process.foreground, process.home
end

---@param server servers.Server
---@param session_id string
---@param window rex.Window
---@return string "claude, nvim"
function M.names(server, session_id, window)
    local names = {}
    for _, pane in ipairs(M.terminals(window)) do
        local name = common.foreground_name((M.foreground(server, session_id, pane.block)))
        if name ~= "" then
            table.insert(names, name)
        end
    end
    return table.concat(names, ", ")
end

return M
