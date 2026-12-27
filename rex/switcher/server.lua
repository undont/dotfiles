-- a server's sessions, tabs and panes. hub.lua runs this outside a plugin, so no
-- rex.tui here

local constants = require("switcher.constants")

local M = {}

---@class servers.Server
---@field call fun(method: string, args: table): table?, string?

local SHELLS = { zsh = true, bash = true, fish = true, sh = true }

---@param server servers.Server
---@return table[]
function M.sessions(server)
    local list = server.call("session.list", {})
    return list and list.sessions or {}
end

---@param server servers.Server
---@param session_id string
---@return string?
function M.session_label(server, session_id)
    for _, session in ipairs(M.sessions(server)) do
        if session.session_id == session_id then
            return session.label
        end
    end
end

-- a session's view and its blocks are only readable, and changeable, once attached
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

---@class servers.Move a tab to another session, or to a new one when to is nil
---@field session string
---@field window string
---@field block string the pane to focus there
---@field to? string
---@field name? string a new session's; rex picks one when it's empty

-- rex keeps a session whose last tab has gone
---@param server servers.Server
---@param session_id string
function M.destroy_if_empty(server, session_id)
    local view = M.attach(server, session_id)
    if view and #view.windows == 0 then
        server.call("session.destroy", { session_id = session_id })
    end
end

---@param server servers.Server
---@param move servers.Move
---@return table? created in the shape session.new_window returns, with its session
---@return string? err
local function move_tab(server, move)
    local to = move.to
    if not to then
        local created, err = server.call("session.create", { label = move.name })
        if not created then
            return nil, err
        end
        to = created.session_id
    end
    M.attach(server, to)
    local moved, err = server.call("session.transfer_window", {
        session_id = move.session,
        window_id = move.window,
        to_session_id = to,
    })
    if not moved then
        if not move.to then
            M.destroy_if_empty(server, to)
        end
        return nil, err
    end
    return { session_id = to, window_id = move.window, block_ids = { move.block } }
end

---@param server servers.Server
---@param call remotes.Call
---@return table?, string?
function M.run(server, call)
    if call.move then
        return move_tab(server, call.move)
    end
    return server.call(call.method, call.args)
end

-- rex.block.call only reaches the session the calling block is in
---@param server servers.Server
---@param session_id string attached first
---@param block_id string
---@param method rex.TerminalMethod|string
---@param args? table
---@return table?, string?
function M.terminal(server, session_id, block_id, method, args)
    return server.call("block.method", {
        session_id = session_id,
        block_id = block_id,
        creator = constants.TERMINAL,
        method = method,
        args = args or {},
    })
end

---@param view rex.View
---@param window_id string
---@return rex.Window?
function M.find_window(view, window_id)
    for _, window in ipairs(view.windows) do
        if window.window_id == window_id then
            return window
        end
    end
end

---@param window rex.Window
---@return table?
function M.tiled_layout(window)
    for _, layer in ipairs(window.layers) do
        if layer.kind == "tiled" then
            return layer.layout
        end
    end
end

local function add_blocks(node, blocks)
    if node.split then
        add_blocks(node.split.before, blocks)
        add_blocks(node.split.after, blocks)
    else
        table.insert(blocks, node.block_id)
    end
end

-- the tiled block ids in layout order, top left first
---@param window rex.Window
---@return string[]
function M.tiled_blocks(window)
    local blocks = {}
    local layout = M.tiled_layout(window)
    if layout then
        add_blocks(layout, blocks)
    end
    return blocks
end

-- the tiled terminals in layout order; a pane's index counts every tiled block
---@param window rex.Window
---@return { block: string, index: integer }[]
function M.terminals(window)
    local is_terminal = {}
    for _, layer in ipairs(window.layers) do
        for _, block in ipairs(layer.blocks) do
            is_terminal[block.block_id] = block.creator_name == constants.TERMINAL
        end
    end
    local found = {}
    for i, block_id in ipairs(M.tiled_blocks(window)) do
        if is_terminal[block_id] then
            table.insert(found, { block = block_id, index = i })
        end
    end
    return found
end

-- the terminal after current in layout order, starting at first and wrapping
-- around; nil once each has had its turn
---@param window rex.Window
---@param first? string
---@param current? string
---@return string?
function M.next_terminal(window, first, current)
    local panes = M.terminals(window)
    local start, at = 1, nil
    for i, pane in ipairs(panes) do
        if pane.block == first then
            start = i
        end
        if pane.block == current then
            at = i
        end
    end
    local following = at and at % #panes + 1 or start
    if at and following == start then
        return nil
    end
    return panes[following] and panes[following].block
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
    local process = M.terminal(server, session_id, block_id, "process")
    if not process then
        return nil
    end
    return process.foreground, process.home
end

-- "-zsh" or "/opt/homebrew/bin/nvim" -> "zsh", "nvim"
---@param fg table a process's foreground
---@return string
function M.program_name(fg)
    local name = (fg.argv0 or fg.name or ""):gsub("^%-", "")
    return name:match("([^/]*)$")
end

---@param fg table a process's foreground
---@return boolean
function M.is_shell(fg)
    return SHELLS[M.program_name(fg)] == true
end

-- the program's name, or the directory's basename for a shell at its prompt
---@param fg? table
---@return string
function M.foreground_name(fg)
    if not fg then
        return ""
    end
    if M.is_shell(fg) then
        return (fg.cwd or ""):match("([^/]*)$")
    end
    return M.program_name(fg)
end

---@param label string
---@return boolean
function M.is_default_tab_label(label)
    return label:match("^Window %x%x%x%x%x%x%x%x$") ~= nil
end

return M
