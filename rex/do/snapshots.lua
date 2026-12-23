-- a tab's layout, directories and scrollback, as arguments that rebuild it

local constants = require("switcher.constants")
local server = require("switcher.server")

local M = {}

local SNAPSHOT_SCROLLBACK_LINES = 2000

-- the block's screen and scrollback as vt sequences, trimmed
local function capture(session_id, block_id)
    local result = server.terminal(rex, session_id, block_id, "format", { format = "vt", trim = true })
    return result and result.content or ""
end

local function last_lines(text, count)
    local lines = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        table.insert(lines, line)
    end
    if lines[#lines] == "" then
        table.remove(lines)
    end
    local first = math.max(1, #lines - count + 1)
    return table.concat(lines, "\n", first)
end

-- linux caps one exec argument at 128 KiB, and a restored block's scrollback
-- is one argument of its command
local MAX_SCROLLBACK_BYTES = 100000

-- the tail of text, at most max bytes, starting on a line
local function tail_bytes(text, max)
    if #text <= max then
        return text
    end
    local cut = text:sub(-max)
    return cut:match("\n(.*)$") or cut
end

-- block_id -> { cwd, scrollback } for the tiled blocks of windows: the cwd of
-- each block's foreground process, and its last SNAPSHOT_SCROLLBACK_LINES of
-- screen and scrollback
local function snapshot_blocks(session_id, windows)
    local blocks = {}
    for _, window in ipairs(windows) do
        for _, block_id in ipairs(server.tiled_blocks(window)) do
            local fg = server.foreground(rex, session_id, block_id)
            local entry = { cwd = fg and fg.cwd }
            local content = capture(session_id, block_id)
            if content ~= "" then
                entry.scrollback = tail_bytes(last_lines(content, SNAPSHOT_SCROLLBACK_LINES), MAX_SCROLLBACK_BYTES)
            end
            blocks[block_id] = entry
        end
    end
    return blocks
end

-- prints the saved scrollback, then the login shell of the host the block
-- runs on, which may not be the one running this script
local RESTORE_SCRIPT = 'printf "%s\\n" "$1"; '
    .. 's=${SHELL:-$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)}; '
    .. 'exec "${s:-/bin/sh}" -l'

-- a session.create / new_window layout node rebuilding a view layout node:
-- each block a login shell in its saved cwd, printing its saved scrollback first
local function layout_node(node, blocks)
    if node.split then
        return {
            split = {
                direction = node.split.direction,
                ratio = node.split.ratio,
                before = layout_node(node.split.before, blocks),
                after = layout_node(node.split.after, blocks),
            },
        }
    end
    local saved = blocks[node.block_id] or {}
    local options = {}
    if saved.cwd then
        options.cwd = saved.cwd
    end
    if saved.scrollback then
        options.command = { "/bin/sh", "-c", RESTORE_SCRIPT, "sh", saved.scrollback }
    end
    local block = { flavor = constants.SHELL }
    if next(options) then
        block.options = options
    end
    return { block = block }
end

-- new_window args rebuilding each window's tiled layout, with its scrollback
function M.windows(session_id, windows)
    local blocks = snapshot_blocks(session_id, windows)
    local snapshots = {}
    for _, window in ipairs(windows) do
        table.insert(snapshots, {
            window_label = window.label,
            layout = layout_node(server.tiled_layout(window), blocks),
        })
    end
    return snapshots
end

return M
