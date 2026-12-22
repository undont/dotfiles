-- leaving the switcher: back to the pane it was opened over, or on to another

local M = {}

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

---@param self table
---@param session_id string
---@param window_id? string the session's current tab when nil
---@return boolean
function M.select(self, session_id, window_id)
    local shown, err = rex.call("client.perform", {
        client_id = self.options.client,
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
    M.select(self, session_id, window_id)
    -- session.select focuses the tab's last focused pane, so this comes after it
    if block_id then
        rex.call("session.focus_block", { session_id = session_id, block_id = block_id })
    end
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
