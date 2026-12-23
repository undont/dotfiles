-- the switcher's side of hub.lua: keeps what each host's last reported, and
-- queues what the switcher wants done there

local focus = require("switcher.focus")
local prompt = require("switcher.ui.prompt")
local recent = require("switcher.recent")
local remembered = require("switcher.hosts.remembered")
local server = require("switcher.server")

local M = {}

-- a hub silent for this long has died or lost its host
local SILENT_SECONDS = 8

---@class remotes.Call
---@field method string
---@field args table
---@field jump? boolean show what it creates, and close

---@class remotes.Remote
---@field rows switcher.Row[]
---@field heard_at number when its hub last reported
---@field sessions? { id: string, text: string }[] nil until its hub first lists them
---@field calls remotes.Call[]
---@field jump? { session: string, window?: string, block?: string }

-- a host's entry, counted as just heard from
---@param self table
---@param host string
---@return remotes.Remote
function M.get(self, host)
    local remotes = self.cache.remotes
    remotes[host] = remotes[host] or { rows = {}, calls = {} }
    remotes[host].heard_at = rex.time.monotonic()
    return remotes[host]
end

---@param self table
---@param host string
---@return switcher.Row[]
function M.rows(self, host)
    local remote = self.cache.remotes[host]
    return remote and remote.rows or {}
end

-- a server's sessions, most recently viewed first on this one. nil and a notice
-- while another host's rows are only remembered ones
---@param self table
---@param host? string
---@param title string the notice's
---@return { id: string, text: string }[]?
function M.sessions(self, host, title)
    if host then
        local sessions = self.cache.remotes[host].sessions
        if not sessions then
            prompt.notice(self, title, "Still connecting to " .. host .. ".")
        end
        return sessions
    end
    local sessions = {}
    for _, session in ipairs(server.sessions(rex)) do
        table.insert(sessions, { id = session.session_id, text = session.label })
    end
    return recent.sort(sessions, "session", function(session)
        return session.id
    end)
end

-- forgets the rows of hosts that have gone quiet
---@param self table
function M.drop_silent(self)
    for _, remote in pairs(self.cache.remotes) do
        if rex.time.monotonic() - remote.heard_at > SILENT_SECONDS then
            remote.rows, remote.calls = {}, {}
            remote.sessions, remote.jump = nil, nil
        end
    end
end

-- shows what a call created
---@param self table
---@param call remotes.Call
---@param result table
local function show_created(self, call, result)
    if result.window_id then
        focus.jump_to_new(self, call.args.session_id, result.window_id, result.block_ids[1])
    else
        focus.jump(self, result.session_id)
    end
end

-- runs calls on the row's server, with a notice when one fails. another host's
-- run after this returns, so true only means they were queued
---@param self table
---@param host? string
---@param title string the notice's
---@param calls remotes.Call[]
---@return boolean ok
function M.perform(self, host, title, calls)
    if host then
        for _, call in ipairs(calls) do
            table.insert(self.cache.remotes[host].calls, call)
        end
        return true
    end
    for _, call in ipairs(calls) do
        local result, err = rex.call(call.method, call.args)
        if err then
            prompt.notice(self, title, tostring(err))
            return false
        end
        if call.jump then
            show_created(self, call, result)
        end
    end
    return true
end

-- the tab view has other hosts' rows only in its all mode
---@param self table
---@param view string
---@return boolean
function M.lists_others(self, view)
    return view ~= "tabs" or self.cache.all_sessions == true
end

-- shows each host's remembered rows until its hub reports the view's own
---@param self table
---@param view string
function M.recall(self, view)
    local shown = M.lists_others(self, view)
    for _, host in ipairs(self.options.hosts or {}) do
        M.get(self, host).rows = shown and remembered.read(host, view) or {}
    end
end

-- takes a hub's report. returns what the switcher should do about it: list,
-- preview or close
---@param self table
---@param remote remotes.Remote
---@param report table
---@param view string the one shown
---@return "list"|"preview"|"close"|nil
function M.receive(self, remote, report, view)
    if report.error then
        remote.jump = nil
        prompt.notice(self, "On " .. report.host, report.error)
    elseif report.jumped then
        return "close"
    elseif report.rows and report.revision == self.cache.revision then
        remote.rows, remote.sessions = report.rows, report.sessions or {}
        -- a tab reached with h/l is only for this switcher
        if next(self.cache.stepped_tabs) == nil and M.lists_others(self, view) then
            remembered.write(report.host, view, report.rows)
        end
        return "list"
    elseif report.preview then
        return "preview"
    end
end

return M
