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
    local other = ends_this and recent.other_session(row.session)
    if other then
        focus.select(self.options.client, other)
    end
    perform(self, row, title, { method = "session.destroy", args = { session_id = row.session } }, ends_this)
end

---@param self table
---@param row kills.Row
---@param title string
local function close_tab(self, row, title)
    if row.siblings == 0 then
        destroy(self, row, title)
        return
    end
    local args = { session_id = row.session, window_id = row.window }
    local ends_this = not row.host and row.window == self.options.window
    perform(self, row, title, { method = "session.close_window", args = args }, ends_this)
end

---@param row switcher.Row a pane's
---@return boolean
local function is_only_pane(row)
    return #server.tiled_blocks(row.view) < 2
end

-- what closing a pane ends
---@param row switcher.Row
---@return "pane"|"tab"|"session"
function M.ends(row)
    if not is_only_pane(row) then
        return "pane"
    end
    return row.siblings > 0 and "tab" or "session"
end

-- closes a pane without asking, with whatever it was the last of
---@param self table
---@param row switcher.Row
---@param title string
function M.close_pane(self, row, title)
    if is_only_pane(row) then
        close_tab(self, row, title)
        return
    end
    local args = { session_id = row.session, block_id = row.block }
    perform(self, row, title, { method = "block.close", args = args }, false)
end

---@param self table
---@param row kills.Row a session's
function M.session(self, row)
    local title = "Kill session"
    -- a remembered row waits for its host
    if not remotes.sessions(self, row.host, title) then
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
    if not remotes.sessions(self, row.host, title) then
        return
    end
    local with_session = row.siblings == 0 and " and its session" or ""
    prompt.confirm(self, "Kill tab '" .. row.label .. "'" .. with_session .. "?", function()
        close_tab(self, row, title)
    end)
end

---@param self table
---@param row switcher.Row a pane's
function M.pane(self, row)
    if is_only_pane(row) then
        M.tab(self, row)
        return
    end
    prompt.confirm(self, "Kill pane '" .. row.label .. "'?", function()
        M.close_pane(self, row, "Kill pane")
    end)
end

return M
