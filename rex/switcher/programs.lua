-- opening and killing the panes that run a given program

local common = require("switcher.common")
local focus = require("switcher.focus")
local listing = require("switcher.listing")
local panes = require("switcher.panes")
local prompt = require("switcher.ui.prompt")
local remotes = require("switcher.hosts.remotes")

local M = {}

-- SIGTERM so the program can exit cleanly, SIGKILL if it's still there
local STOP = [[
kill -TERM "$1" || exit 0
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    kill -0 "$1" 2>/dev/null || exit 0
    sleep 0.1
done
kill -KILL "$1"
]]

---@param program string
---@param directory? string
---@return table
local function shell_running(program, directory)
    local options = { cwd = directory, initial_input = program .. "\r" }
    return { block = { flavor = common.SHELL_FLAVOR, options = options } }
end

-- a new tab with the program typed into its shell: in the origin session and
-- directory, or in the selected row's when that's on another host
---@param self table
---@param program string
---@param row? switcher.Row
function M.create(self, program, row)
    if row and row.host then
        local args = { session_id = row.session, layout = shell_running(program, row.directory) }
        remotes.perform(self, row.host, { { method = "session.new_window", args = args, jump = true } })
        return
    end
    local origin = self.options
    local fg = origin.block and panes.foreground(rex, origin.session, origin.block)
    local created, err = rex.call("session.new_window", {
        session_id = origin.session,
        layout = shell_running(program, fg and fg.cwd or os.getenv("HOME")),
    })
    if not created then
        prompt.notice(self, "New " .. program, tostring(err))
        return
    end
    focus.jump(self, origin.session, created.window_id, created.block_ids[1])
end

---@param self table
---@param row switcher.Row its label is the program
---@param pid integer
local function stop(self, row, pid)
    local now = panes.foreground(rex, row.session, row.block)
    if not now or now.pid ~= pid then
        prompt.notice(self, "Kill " .. row.label, "It's no longer running.")
        return false
    end
    rex.exec({ "/bin/sh", "-c", STOP, "sh", tostring(pid) })
    return true
end

-- stop the program, then close its pane. a pid only means something on this
-- machine, so on another host closing the pane is what ends it
---@param self table
---@param row switcher.Row its label is the program
function M.kill(self, row)
    local title = "Kill " .. row.label
    local close = { { method = "block.close", args = { session_id = row.session, block_id = row.block } } }
    if row.host then
        local message = string.format("Kill %s in %s and close its pane?", row.label, listing.where(row))
        prompt.confirm(self, title, message, function()
            remotes.perform(self, row.host, close)
        end)
        return
    end
    local fg = panes.foreground(rex, row.session, row.block)
    if not fg or not fg.pid then
        return
    end
    local message = string.format("Kill %s (pid %d) and close its pane?", row.label, fg.pid)
    prompt.confirm(self, title, message, function()
        if stop(self, row, fg.pid) then
            remotes.perform(self, nil, close)
        end
    end)
end

return M
