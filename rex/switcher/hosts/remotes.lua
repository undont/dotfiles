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
---@field method? string
---@field args? table
---@field move? servers.Move in place of a method
---@field jump? boolean show what it creates or moves, and close
---@field ask? boolean send its result back

---@class remotes.Remote
---@field rows switcher.Row[]
---@field heard_at number when its hub last reported
---@field listed? string the view rows were last read for, nil while the app isn't connected to it
---@field sessions? { id: string, text: string }[] nil until its hub first lists them
---@field calls remotes.Call[]
---@field jump? { session: string, window?: string, block?: string }
---@field asked? { notice: table, done: fun(result: table) } what M.ask waits for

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

-- whether a host is connected and has nothing to list in a view
---@param self table
---@param host string
---@param view string
---@return boolean
function M.is_empty(self, host, view)
    local remote = self.cache.remotes[host]
    return remote ~= nil and remote.listed == view and #remote.rows == 0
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
            remote.sessions, remote.jump, remote.asked, remote.listed = nil, nil, nil, nil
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

-- nothing here runs once the switcher has closed, so an action closes it and shows the tab
---@param self table
---@param title string the notice's
---@param move servers.Move
---@param session_id string the one it's in now
---@return boolean
local function show_moved(self, title, move, session_id)
    -- moving a tab makes this client its terminals' owner, and select_new waits for the app to be
    rex.call("session.disown_block", { session_id = session_id })
    -- the switcher moves with the tab it's over
    local over_moved = move.window == self.options.window
    if not over_moved then
        focus.origin(self)
    end
    self.cache.closed = true
    local _, err = rex.call("client.action", {
        action = "switcher_show_moved_tab",
        args = {
            client = self.options.client,
            session = session_id,
            window = move.window,
            block = move.block,
            from = move.session,
            switcher = self.id,
            switcher_session = over_moved and session_id or self.options.session,
        },
    })
    if err then
        self.cache.closed = nil
        prompt.notice(self, title, tostring(err))
        return false
    end
    return true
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
        local result, err = server.run(rex, call)
        if err then
            prompt.notice(self, title, tostring(err))
            return false
        end
        if call.move then
            if not show_moved(self, title, call.move, result.session_id) then
                return false
            end
        elseif call.jump then
            show_created(self, call, result)
        end
    end
    return true
end

-- runs a call on the row's server and hands over its result, under a notice that drops
-- the result when it's closed first
---@param self table
---@param host? string
---@param title string the notice's
---@param waiting string its message
---@param call remotes.Call
---@param done fun(result: table)
function M.ask(self, host, title, waiting, call, done)
    prompt.notice(self, title, waiting)
    local notice = self.cache.prompt
    if host then
        local remote = self.cache.remotes[host]
        call.ask = true
        remote.asked = { notice = notice, done = done }
        table.insert(remote.calls, call)
        return
    end
    self:after(0, function()
        local result, err = server.run(rex, call)
        if self.cache.prompt == notice then
            if result then
                done(result)
            else
                prompt.notice(self, title, tostring(err))
            end
        end
        self:redraw()
    end)
end

-- shows each host's remembered rows until its hub reports the view's own
---@param self table
---@param view string
function M.recall(self, view)
    for _, host in ipairs(self.options.hosts or {}) do
        M.get(self, host).rows = remembered.read(host, view)
    end
end

-- takes a hub's report. returns what the switcher should do about it: list,
-- preview, close, or only redraw for an answer
---@param self table
---@param remote remotes.Remote
---@param report table
---@param view string the one shown
---@return "list"|"preview"|"close"|"answer"|nil
function M.receive(self, remote, report, view)
    if report.error then
        remote.jump, remote.asked = nil, nil
        prompt.notice(self, "On " .. report.host, report.error)
    elseif report.jumped then
        return "close"
    elseif report.answer then
        local asked = remote.asked
        remote.asked = nil
        if asked and self.cache.prompt == asked.notice then
            asked.done(report.answer)
        end
        return "answer"
    elseif report.rows and report.revision == self.cache.revision then
        remote.rows, remote.sessions = report.rows, report.sessions
        remote.listed = report.sessions and view or nil
        -- a tab reached with [/] is only for this switcher
        if next(self.cache.stepped_tabs) == nil then
            remembered.write(report.host, view, report.rows)
        end
        return "list"
    elseif report.preview then
        return "preview"
    end
end

return M
