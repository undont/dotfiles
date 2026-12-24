-- killing a session, a tab or a pane: a tab's only pane takes the tab with it, and a
-- session's only tab the session.
-- shared by the switcher's views and the kill keys' prompt

local focus = require("switcher.focus")
local prompt = require("switcher.ui.prompt")
local recent = require("switcher.recent")
local remotes = require("switcher.hosts.remotes")
local server = require("switcher.server")
local shared = require("switcher.rows.shared")

local M = {}

---@class kills.Row the part of a switcher.Row a kill needs
---@field host? string
---@field session string
---@field window? string
---@field label string
---@field place string
---@field siblings? integer a tab's

---@param self table
---@param row kills.Row
---@param title string
---@return boolean? nil when its host hasn't said yet, with a notice open
local function has_other_session(self, row, title)
    local sessions = remotes.sessions(self, row.host, title)
    return sessions and #sessions > 1
end

---@param self table
---@param row kills.Row
---@param title string
---@param call remotes.Call
---@param ends_this boolean whether this block goes with what it was opened over
local function perform(self, row, title, call, ends_this)
    self.cache.closed = ends_this or nil
    if not remotes.perform(self, row.host, title, { call }) then
        self.cache.closed = nil
    end
end

---@param self table
---@param row kills.Row
---@param title string
local function destroy(self, row, title)
    local ends_this = not row.host and row.session == self.options.session
    if ends_this then
        focus.select(self.options.client, recent.other_session(row.session))
    end
    perform(self, row, title, { method = "session.destroy", args = { session_id = row.session } }, ends_this)
end

---@param self table
---@param row kills.Row a session's
function M.session(self, row)
    local title = "Kill session"
    local has_other = has_other_session(self, row, title)
    if has_other == nil then
        return
    end
    if not has_other then
        prompt.notice(self, title, "Can't kill " .. shared.where(row) .. ": it's the only session there.")
        return
    end
    prompt.confirm(self, "Kill session " .. shared.where(row) .. "?", function()
        destroy(self, row, title)
    end)
end

---@param self table
---@param row kills.Row a tab's
function M.tab(self, row)
    local title = "Kill tab"
    if row.siblings > 0 then
        prompt.confirm(self, "Kill tab '" .. row.label .. "'?", function()
            local args = { session_id = row.session, window_id = row.window }
            local ends_this = not row.host and row.window == self.options.window
            perform(self, row, title, { method = "session.close_window", args = args }, ends_this)
        end)
        return
    end
    local has_other = has_other_session(self, row, title)
    if has_other == nil then
        return
    end
    if has_other then
        prompt.confirm(self, "Kill tab '" .. row.label .. "' and its session?", function()
            destroy(self, row, title)
        end)
    else
        prompt.notice(self, title, "Can't kill '" .. row.label .. "': it's the only tab of the only session there.")
    end
end

---@param self table
---@param row switcher.Row a pane's
function M.pane(self, row)
    if #server.tiled_blocks(row.view) < 2 then
        M.tab(self, row)
        return
    end
    prompt.confirm(self, "Kill pane '" .. row.label .. "'?", function()
        local args = { session_id = row.session, block_id = row.block }
        perform(self, row, "Kill pane", { method = "block.close", args = args }, false)
    end)
end

return M
