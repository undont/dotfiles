-- reads one host for an open switcher on another: lists the view it's on, reads
-- the screens of the row it has selected, and runs its actions there. a block
-- handles one thing at a time and can't reach other hosts, so the machine
-- running the app runs one of these per host, which ends when the switcher closes
-- run with: rex do --all hub.lua host=READ seat=SWITCHER session=ID block=ID client=ID
--   host and seat are rex hosts labels, or "this mac" for this machine

local home = os.getenv("HOME")
package.path = home .. "/.config/rex/do/?.lua;" .. home .. "/.config/rex/?.lua;" .. package.path

local listing = require("plugins.listing")
local panes = require("plugins.panes")
local remembered = require("plugins.remembered")
local screens = require("plugins.screens")

local CREATOR = "com.dotfiles.switcher"
local LIST_SECONDS = 2
local PREVIEW_SECONDS = 0.5
local IDLE_SECONDS = 0.05

local THIS_MACHINE = "this mac"

local host = tostring(rex.args.host)
local seat = tostring(rex.args.seat)
local session = tostring(rex.args.session)
local block = tostring(rex.args.block)
local client = tostring(rex.args.client)

---@param label string
---@return servers.Server
local function server(label)
    return label == THIS_MACHINE and rex or rex.server(label)
end

-- remote is the host this reads, and switcher the one the block is on
local remote, switcher = server(host), server(seat)

-- hands the switcher what was read and returns what it wants next, or nil once
-- it has closed
---@param report table
---@return table?
local function sync(report)
    report.host = host
    local want = switcher.call("block.method", {
        session_id = session,
        block_id = block,
        creator = CREATOR,
        method = "sync",
        args = report,
    })
    return want
end

---@param on servers.Server
---@param matches fun(client: table): boolean
---@return table?
local function find_client(on, matches)
    local list = on.call("client.list", {})
    for _, candidate in ipairs(list and list.clients or {}) do
        if matches(candidate) then
            return candidate
        end
    end
end

-- the app that opened the switcher, as this machine's server knows it
local app = find_client(rex, function(candidate)
    return candidate.client_id == client
end)

-- the same app's client on the host, nil when it has disconnected from it. it
-- has its own id on every server, and one label on all of them
---@return table?
local function app_there()
    return app
        and find_client(remote, function(candidate)
            local info = candidate.info or {}
            return info.kind == "app" and info.label == app.info.label and candidate.connection_state == "connected"
        end)
end

---@param target { session: string, window?: string, block?: string }
---@return string? err
local function jump(target)
    local there = app_there()
    if not there then
        return "This app isn't connected to " .. host .. "."
    end
    local shown, err = remote.call("client.perform", {
        client_id = there.client_id,
        action = "session.select",
        args = { session_id = target.session, window_id = target.window },
    })
    if not shown then
        return tostring(err)
    end
    if target.block then
        panes.attach(remote, target.session)
        remote.call("session.focus_block", { session_id = target.session, block_id = target.block })
    end
end

-- runs the calls in turn, and shows what one with jump set created
---@param calls remotes.Call[]
---@return string? err, boolean? jumped
local function perform(calls)
    for _, call in ipairs(calls) do
        local result, err = remote.call(call.method, call.args)
        if err then
            return err
        end
        if call.jump then
            local failed = jump({
                session = result.session_id or call.args.session_id,
                window = result.window_id,
                block = result.block_ids and result.block_ids[1],
            })
            return failed, failed == nil
        end
    end
end

---@param want table
---@return table report
local function list(want)
    if app and not app_there() then
        return { revision = want.revision, rows = {}, sessions = {} }
    end
    local sessions = {}
    for _, found in ipairs(panes.sessions(remote)) do
        table.insert(sessions, { id = found.session_id, text = found.label })
    end
    local rows = listing[want.view]({
        server = remote,
        host = host,
        switcher = block,
        origin_session = session,
        all_sessions = want.all_sessions,
        stepped_tabs = want.stepped_tabs,
    })
    -- the switcher reads this file on its own host. a tab reached with h/l is only
    -- for this switcher, and the tab view lists other hosts only in its all mode
    if seat == THIS_MACHINE and next(want.stepped_tabs or {}) == nil and (want.view ~= "tabs" or want.all_sessions) then
        remembered.write(host, want.view, rows)
    end
    return { revision = want.revision, rows = rows, sessions = sessions }
end

switcher.call("session.attach", { session_id = session })
local listed, listed_at = nil, 0
local shown, shown_at = nil, 0
local want = sync({})
while want do
    local report = {}
    local now = rex.time.monotonic()
    if want.jump then
        report.error = jump(want.jump)
        report.jumped = report.error == nil
    elseif want.calls and #want.calls > 0 then
        report.error, report.jumped = perform(want.calls)
        listed = nil
    elseif want.revision ~= listed or now - listed_at >= LIST_SECONDS then
        report = list(want)
        listed, listed_at = want.revision, now
    elseif want.preview and (want.preview.key ~= shown or now - shown_at >= PREVIEW_SECONDS) then
        report.preview = {
            key = want.preview.key,
            boxes = screens.row(remote, want.preview, want.preview.whole_tab),
        }
        shown, shown_at = want.preview.key, now
    else
        rex.sleep(IDLE_SECONDS)
    end
    want = sync(report)
end
