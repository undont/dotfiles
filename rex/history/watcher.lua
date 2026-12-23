-- log which session, tab and pane you look at, for the pickers' most-recent
-- order. rex has no "session switched" event, so a pane's size change or the
-- app connecting to its data marks its session as viewed; within it, view
-- changes carry tab and pane focus
-- it also keeps the tab history init.lua steps back and forward through, one
-- history across hosts: the machine running the app runs one of these per
-- server, all writing its own cache (start_recent in switcher/hosts/init.lua)
-- run with: rex [-S HOST] do --all watcher.lua [host=HOST]

local config = os.getenv("HOME") .. "/.config/rex"
package.path = config .. "/?.lua;" .. package.path
local common = require("switcher.common")
local history = require("history.jumplist")

local cache = common.CACHE
-- the server this watcher listens to: "" for the home server, else its rex
-- hosts label. only the home server's visits feed the pickers' recent order
local host = rex.args.host and tostring(rex.args.host) or ""
local log_path = cache .. "/recent"
-- lines are session, tab, pane. the log only needs each entry's latest line,
-- so it's compacted at start and once it grows past this
local MAX_LINES = 1000

local last_entry = ""
local last_session, last_seen = "", 0
local appended = 0

-- back/forward history: "host<tab>session<tab>window" lines, oldest first, plus
-- how many entries back from the newest init.lua has stepped (0 = at the
-- newest). current holds the host and session on screen, which every
-- watcher reads, since each only sees its own server's switches
local nav_history = cache .. "/nav/history"
local nav_position = cache .. "/nav/position"
local nav_current = cache .. "/nav/current"
local nav_jumps = cache .. "/nav/jumps"
-- how long after a init.lua jump its events can still arrive
local JUMP_SECONDS = 2
rex.exec({ "mkdir", "-p", cache .. "/nav" })

local function read_lines(path)
    local lines = {}
    local f = io.open(path, "r")
    if not f then
        return lines
    end
    for line in f:lines() do
        table.insert(lines, line)
    end
    f:close()
    return lines
end

-- the last jump whose tab has shown; a different tab after that is a visit
local shown_jump = ""

-- whether tab is on screen because of a init.lua jump still on its way. only a
-- session that a recent jump left or went to can be: you went to any other
---@param tab string
---@return boolean
local function jump_pending(tab)
    local session = tab:match("^[^\t]*\t[^\t]*\t")
    local latest, involved = "", false
    for _, jump in ipairs(read_lines(nav_jumps)) do
        local time = tonumber(jump:match("^%d+"))
        if time and os.time() - time <= JUMP_SECONDS then
            latest = jump
            involved = involved or jump:find("\t" .. session, 1, true) ~= nil
        end
    end
    if not involved then
        return false
    end
    local target, shown = latest:match("^%d+\t([^\t]*\t[^\t]*\t[^\t]*)\t.*\t([^\t]*)$")
    if tab == target or shown == "shown" then
        shown_jump = latest
    end
    return latest ~= shown_jump
end

-- the tab at the current position is no visit: a repeat event, or the tab a
-- init.lua jump landed on. the history is shared with the other hosts'
-- watchers, so it's the only record of where you are
local function nav_visit(tab)
    local lines = read_lines(nav_history)
    local position = tonumber(common.read_file(nav_position)) or 0
    if not history.visit(lines, position, tab) then
        return
    end
    -- another host's watcher writes the same file, so it's replaced whole
    common.write_file(nav_history .. ".tmp", table.concat(lines, "\n") .. "\n")
    os.rename(nav_history .. ".tmp", nav_history)
    common.write_file(nav_position, "0")
end

-- rewrite this host's history entries: fn gets an entry's session and window
-- and returns the session it belongs to now, or nil to drop it. an entry that
-- repeats the one before it is dropped too, since stepping onto it goes nowhere.
-- the position keeps pointing at the same entry, or the next older one when
-- that entry goes
---@param fn fun(session: string, window: string): string?
local function nav_edit(fn)
    local lines = read_lines(nav_history)
    local position = tonumber(common.read_file(nav_position)) or 0
    local kept, newer = {}, 0
    for i, line in ipairs(lines) do
        local entry_host, session, window = line:match("^([^\t]*)\t([^\t]*)\t(.*)$")
        local entry = line
        if entry_host == host then
            local now = fn(session, window)
            entry = now and host .. "\t" .. now .. "\t" .. window
        end
        if entry and entry ~= kept[#kept] then
            table.insert(kept, entry)
            if i > #lines - position then
                newer = newer + 1
            end
        end
    end
    if table.concat(kept, "\n") == table.concat(lines, "\n") then
        return
    end
    -- another host's watcher writes the same file, so it's replaced whole
    common.write_file(nav_history .. ".tmp", table.concat(kept, "\n") .. "\n")
    os.rename(nav_history .. ".tmp", nav_history)
    common.write_file(nav_position, tostring(newer))
end

-- each open window's session, or nil when a lookup fails, so a
-- failed lookup drops nothing
local function open_windows()
    local ok, sessions = pcall(common.sessions)
    if not ok or not sessions then
        return nil
    end
    local open = {}
    for _, session in ipairs(sessions) do
        local viewed, view = pcall(common.view, session.session_id)
        if not viewed or not view then
            return nil
        end
        for _, window in ipairs(view.windows) do
            open[window.window_id] = session.session_id
        end
    end
    return open
end

-- rewrite the log keeping only the latest line for each entry, in order,
-- and dropping entries for tabs that have closed
---@param open table<string, string>?
local function compact(open)
    local lines, latest = {}, {}
    for _, line in ipairs(read_lines(log_path)) do
        local window = line:match("^[^\t]*\t([^\t]*)")
        if not open or open[window] then
            table.insert(lines, line)
            latest[line] = #lines
        end
    end
    local tmp = log_path .. ".tmp"
    local out = assert(io.open(tmp, "w"))
    for i, line in ipairs(lines) do
        if latest[line] == i then
            out:write(line, "\n")
        end
    end
    out:close()
    os.rename(tmp, log_path)
    appended = 0
end

-- the active tab and its focused pane, skipping a picker popup, which takes
-- focus while it's open
local function focus_of(session)
    -- some builds' --all delivers every session's events without attaching to
    -- them, and reading a view needs the attachment; attaching returns the view
    local ok, attached = pcall(rex.session.attach, { session_id = session })
    local view = ok and attached and attached.view
    if not view then
        return nil, nil
    end
    for _, win in ipairs(view.windows) do
        if win.window_id == view.active_window_id then
            for _, layer in ipairs(win.layers) do
                for _, block in ipairs(layer.blocks) do
                    if block.block_id == win.focused_block_id and block.label == "picker" then
                        return nil, nil
                    end
                end
            end
            return win.window_id, win.focused_block_id
        end
    end
    return nil, nil
end

local settling = false

local function record(session)
    local window, block = focus_of(session)
    if not window then
        return
    end
    local tab = host .. "\t" .. session .. "\t" .. window
    if jump_pending(tab) then
        -- in case no event follows once the jump is over
        if not settling then
            settling = true
            rex.after(JUMP_SECONDS + 1, function()
                settling = false
                local shown_host, shown = (common.read_file(nav_current) or ""):match("^([^\t]*)\t(.*)$")
                if shown_host == host then
                    record(shown)
                end
            end)
        end
    else
        nav_visit(tab)
    end
    local entry = session .. "\t" .. window .. "\t" .. (block or "")
    if entry == last_entry then
        return
    end
    last_entry = entry
    if block then
        -- the records are on the pane's own host
        rex.call("client.action", { action = "clear_finished_processes", args = { block = block } })
    end
    if host ~= "" then
        return
    end
    local out = io.open(log_path, "a")
    if not out then
        return
    end
    out:write(entry, "\n")
    out:close()
    appended = appended + 1
    if appended >= MAX_LINES then
        compact(open_windows())
    end
end

---@param session string
local function session_shown(session)
    -- a switch resizes every pane in the session at once; one visit is enough,
    -- unless another host's session was shown in between
    local now = os.time()
    local current = host .. "\t" .. session
    local still_shown = common.read_file(nav_current) == current
    if still_shown and session == last_session and now - last_seen < 2 then
        return
    end
    last_session, last_seen = session, now
    common.write_file(nav_current, current)
    record(session)
end

rex.on("terminal.size_changed", function(_, ev)
    session_shown(ev.session_id)
end)

-- the app opens a data connection to each pane of a session it switches to,
-- which only the server's log shows. a log can only be read on its own machine,
-- so other hosts' sessions have the size changes alone
local function follow_log()
    local partial = ""
    rex.exec.start({ tostring(rex.args.rex), "server", "logs", "--follow", "--lines", "1" }, {
        stderr = false,
        stdout = function(chunk)
            local text = partial .. chunk
            partial = text:match("[^\n]*$")
            for line in text:gmatch("([^\n]*)\n") do
                local session = line:match("request_id=rex%-app%-%d+ netapi_method=data%.connect session_id=(%S+)")
                if session then
                    session_shown(session)
                end
            end
        end,
    })
end

-- a moved tab closes in one session and opens, with the same id, in another,
-- so the close is acted on after the open has had a chance to claim the entries
rex.on("window_created", function(_, ev)
    nav_edit(function(session, window)
        return window == ev.window_id and ev.session_id or session
    end)
end)

rex.on("window_closed", function(_, ev)
    rex.after(1, function()
        nav_edit(function(session, window)
            if session == ev.session_id and window == ev.window_id then
                return nil
            end
            return session
        end)
    end)
end)

rex.on("session_destroyed", function(_, ev)
    nav_edit(function(session)
        return session ~= ev.session_id and session or nil
    end)
end)

-- tab and pane focus changes; only for the session on screen, on whichever
-- host, since any session's view changes when something in it does, seen or not
rex.on("session_view_changed", function(_, ev)
    if common.read_file(nav_current) == host .. "\t" .. ev.session_id then
        record(ev.session_id)
    end
end)

-- the home server's watcher starts one for each other host that has none, and
-- checks again every SUPERVISE_SECONDS: one for a host that doesn't answer
-- exits, and comes back once the host does
local SUPERVISE_SECONDS = 30
local SELF = os.getenv("HOME") .. "/.config/rex/history/watcher.lua"

local function supervise()
    for _, label in ipairs(rex.servers()) do
        local pattern = "do --all .*/rex/history/watcher\\.lua host=" .. label .. "$"
        local running = rex.exec({ "/usr/bin/pgrep", "-f", pattern })
        if not (running and running.ok) then
            rex.exec.start(
                { tostring(rex.args.rex), "-S", label, "do", "--all", SELF, "host=" .. label },
                { detach = true, stdout = false, stderr = false }
            )
        end
    end
end

-- closes while no watcher ran leave entries behind
local open_at_start = open_windows()
if open_at_start then
    nav_edit(function(_, window)
        return open_at_start[window]
    end)
end

if host == "" then
    compact(open_at_start)
end

if host == "" and rex.args.rex then
    follow_log()
    supervise()
    rex.every(SUPERVISE_SECONDS, supervise)
end
