-- leaving the switcher: back to the pane it was opened over, or on to another

local server = require("switcher.server")

local M = {}

local SELECT_TRIES = 3
local TAKEOVER_SECONDS = 0.3

-- focus leaves this block before it closes, or rex picks the pane to focus
---@param self table
function M.origin(self)
    local origin = self.options
    if origin.block then
        rex.call("session.focus_block", { session_id = origin.session, block_id = origin.block })
    end
end

---@param self table
function M.close(self)
    self.cache.closed = true
    self:close()
end

---@param self table
function M.back(self)
    M.origin(self)
    M.close(self)
end

---@param client string
---@param session_id string
---@param window_id? string the session's current tab when nil
---@return boolean
function M.select(client, session_id, window_id)
    local shown, err = rex.call("client.perform", {
        client_id = client,
        action = "session.select",
        args = { session_id = session_id, window_id = window_id },
    })
    if not shown then
        rex.log("warn", "switcher: session.select: " .. tostring(err))
    end
    return shown ~= nil
end

---@param self table
---@param session_id string
---@param window_id? string
---@param block_id? string the tab's last focused pane when nil
function M.jump(self, session_id, window_id, block_id)
    M.origin(self)
    M.select(self.options.client, session_id, window_id)
    -- session.select focuses the tab's last focused pane, so this comes after it
    if block_id then
        rex.call("session.focus_block", { session_id = session_id, block_id = block_id })
    end
    M.close(self)
end

---@param client string
---@param session_id string
---@param block_id string
---@return boolean
local function app_has(client, session_id, block_id)
    local size = server.terminal(rex, session_id, block_id, "size")
    return size ~= nil and size.owner == client
end

-- the app can accept session.select for a tab made just before it and stay where it
-- is. it takes over the terminals of a tab it shows, so it's asked again until it has
---@param client string
---@param session_id string
---@param window_id string
---@param block_id string a terminal in it
function M.select_new(client, session_id, window_id, block_id)
    for _ = 1, SELECT_TRIES do
        if not M.select(client, session_id, window_id) then
            break
        end
        local deadline = rex.time.monotonic() + TAKEOVER_SECONDS
        while not app_has(client, session_id, block_id) and rex.time.monotonic() < deadline do
            rex.sleep(0.02)
        end
        if app_has(client, session_id, block_id) then
            break
        end
    end
end

---@param self table
---@param session_id string
---@param window_id string
---@param block_id string a terminal in it
function M.jump_to_new(self, session_id, window_id, block_id)
    M.origin(self)
    M.select_new(self.options.client, session_id, window_id, block_id)
    M.close(self)
end

-- on another host the hub does it, and the switcher closes once it has
---@param self table
---@param row switcher.Row
function M.jump_to(self, row)
    if row.host then
        self.cache.remotes[row.host].jump = { session = row.session, window = row.window, block = row.block }
        return
    end
    M.jump(self, row.session, row.window, row.block)
end

return M
