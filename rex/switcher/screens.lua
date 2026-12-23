-- the screens a preview shows, as plain data: one pane, or a whole tab's.
-- hub.lua reads another host's with this, so no rex.tui here

local constants = require("switcher.constants")
local servers = require("switcher.server")

local M = {}

---@class screens.Box
---@field block string
---@field rect rex.Rect fractions of the window
---@field label string
---@field is_terminal boolean
---@field minimized boolean
---@field text? string its screen, as terminal output
---@field title? string set on a minimised box
---@field columns? integer the terminal's own size, set on a pane shown alone
---@field rows? integer

---@param layer rex.Layer
---@param add fun(block: rex.ViewBlock, rect: rex.Rect)
local function each_block(layer, add)
    local blocks = {}
    for _, block in ipairs(layer.blocks) do
        blocks[block.block_id] = block
    end
    local function visit(node)
        if node.split then
            visit(node.split.before)
            visit(node.split.after)
        elseif blocks[node.block_id] then
            add(blocks[node.block_id], node.rect)
        end
    end
    if layer.layout then
        visit(layer.layout)
    end
end

-- the window's blocks, back to front, without a picker floating over it
---@param window rex.Window
---@return screens.Box[]
local function window_boxes(window)
    local boxes = {}
    for _, layer in ipairs(window.layers) do
        each_block(layer, function(block, rect)
            if block.label == constants.PICKER_LABEL then
                return
            end
            table.insert(boxes, {
                block = block.block_id,
                rect = rect,
                label = block.label,
                is_terminal = block.creator_name == constants.TERMINAL,
                minimized = layer.state == "minimized",
            })
        end)
    end
    return boxes
end

---@param server servers.Server
---@param session_id string
---@param box screens.Box
local function read_box(server, session_id, box)
    if not box.is_terminal then
        box.title = box.label
        box.text = box.label
        return
    end
    if box.minimized then
        local title = servers.terminal(server, session_id, box.block, "title")
        box.title = title and title.title ~= "" and title.title or box.label
        return
    end
    local result, err = servers.terminal(server, session_id, box.block, "format", {
        format = "vt",
        trim = true,
        area = { from = { tag = "active", x = 0, y = 0 } },
    })
    box.text = result and result.content or err or ""
end

---@param server servers.Server
---@param session_id string
---@param boxes screens.Box[]
---@return screens.Box[]
local function read_boxes(server, session_id, boxes)
    for _, box in ipairs(boxes) do
        read_box(server, session_id, box)
    end
    return boxes
end

---@param server servers.Server
---@param session_id string
---@param window rex.Window
---@return screens.Box[]
function M.tab(server, session_id, window)
    return read_boxes(server, session_id, window_boxes(window))
end

---@param server servers.Server
---@param session_id string
---@param block_id string a terminal
---@return screens.Box[]
function M.pane(server, session_id, block_id)
    local box = { block = block_id, rect = { 0, 0, 1, 1 }, label = "", is_terminal = true, minimized = false }
    local size = servers.terminal(server, session_id, block_id, "size")
    if size then
        box.columns, box.rows = size.columns, size.rows
    end
    return read_boxes(server, session_id, { box })
end

-- what a row previews
---@param server servers.Server
---@param row { session: string, view: rex.Window, shown_block?: string }
---@param whole_tab boolean
---@return screens.Box[]
function M.row(server, row, whole_tab)
    if whole_tab or not row.shown_block then
        return M.tab(server, row.session, row.view)
    end
    return M.pane(server, row.session, row.shown_block)
end

return M
