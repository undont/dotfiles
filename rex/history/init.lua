-- back/forward through visited tabs on any host, from the history
-- watcher.lua keeps on the machine running the app. runs inside the action, as
-- the app then makes the calls to other hosts over the connections it has open

local history = require("history.jumplist")
local constants = require("switcher.constants")
local files = require("switcher.files")
local hosts = require("switcher.hosts")
local layers = require("switcher.layers")

local MAX_JUMPS = 20
-- how long a jump can take to show its tab
local JUMP_SECONDS = 2

local NAV = constants.CACHE .. "/nav/"

-- start watcher.lua unless one is running, so a config reload doesn't start a
-- second; it starts the other hosts' watchers itself, since rex.servers() is
-- empty while the config loads. only on the machine running the app, which keeps
-- the history. rex's own path has a space in it, so the match is on the arguments
local function start_watcher()
    if not constants.HAS_APP then
        return
    end
    local running = rex.exec({ "/usr/bin/pgrep", "-f", "do --all .*/rex/history/watcher\\.lua rex=" })
    if running and running.ok then
        return
    end
    local script = constants.ROOT .. "/history/watcher.lua"
    rex.exec.start(
        { constants.REX_BIN, "do", "--all", script, "rex=" .. constants.REX_BIN },
        { detach = true, stdout = false, stderr = false }
    )
end

start_watcher()

---@class nav.Jump
---@field time integer
---@field target string "host<tab>session<tab>window", as in the history
---@field from string the tab the key was pressed in
---@field shown boolean the target was its session's active tab already

---@return nav.Jump[]
local function recent_jumps()
    local jumps = {}
    for _, line in ipairs(files.read_lines(NAV .. "jumps")) do
        local time, target, from = line:match("^(%d+)\t([^\t]*\t[^\t]*\t[^\t]*)\t([^\t]*\t[^\t]*\t[^\t]*)\t")
        if time and os.time() - tonumber(time) <= JUMP_SECONDS then
            table.insert(jumps, { time = tonumber(time), target = target, from = from })
        end
    end
    return jumps
end

-- watcher.lua reads these lines to tell a jump's events from a visit
---@param jump nav.Jump
local function record_jump(jump)
    local jumps = files.read_lines(NAV .. "jumps")
    table.insert(jumps, table.concat({ jump.time, jump.target, jump.from, jump.shown and "shown" or "" }, "\t"))
    while #jumps > MAX_JUMPS do
        table.remove(jumps, 1)
    end
    files.write(NAV .. "jumps", table.concat(jumps, "\n") .. "\n")
end

---@param ctx rex.Context
---@param host? string
---@param session_id string
---@param window_id string
---@return boolean exists
---@return boolean? active
local function find_tab(ctx, host, session_id, window_id)
    -- a view is refused on a session that isn't attached
    local attached = hosts.call(ctx, host, "session.attach", { session_id = session_id })
    for _, window in ipairs(attached and attached.view.windows or {}) do
        if window.window_id == window_id then
            return true, attached.view.active_window_id == window_id
        end
    end
    return false
end

---@param ctx rex.Context
---@return string? tab
local function pressed_in(ctx)
    local attached = hosts.call(ctx, ctx.server, "session.attach", { session_id = ctx.session_id })
    local window_id = attached and attached.view.active_window_id
    if window_id then
        return (ctx.server or "") .. "\t" .. ctx.session_id .. "\t" .. window_id
    end
end

-- the app sends no event for a switch to a session whose panes are already the
-- right size, so watcher.lua can miss the tab the key was pressed in
---@param tab string
---@param jumps nav.Jump[]
local function record_visit(tab, jumps)
    -- until a jump's tab shows, the key still comes from an earlier one
    for _, jump in ipairs(jumps) do
        if tab == jump.from or tab == jump.target then
            return
        end
    end
    local entries = files.read_lines(NAV .. "history")
    local position = tonumber(files.read_lines(NAV .. "position")[1]) or 0
    if not history.visit(entries, position, tab) then
        return
    end
    files.write(NAV .. "history", table.concat(entries, "\n") .. "\n")
    files.write(NAV .. "position", "0")
end

-- step through the history, oldest first, skipping tabs that have closed and
-- hosts that don't answer; positions count back from the newest entry
---@param step integer
---@return fun(ctx: rex.Context)
local function nav(step)
    return function(ctx)
        local jumps = recent_jumps()
        local from = pressed_in(ctx)
        if from then
            record_visit(from, jumps)
        end
        local entries = files.read_lines(NAV .. "history")
        local target = (tonumber(files.read_lines(NAV .. "position")[1]) or 0) + step
        local down = {}
        while target >= 0 and target < #entries do
            local entry = entries[#entries - target]
            local label, session_id, window_id = entry:match("^([^\t]*)\t([^\t]*)\t(.*)$")
            if label and not down[label] then
                local host = label ~= "" and label or nil
                local answered, exists, active = pcall(find_tab, ctx, host, session_id, window_id)
                down[label] = not answered
                if answered and exists then
                    -- written before the jump, so watcher.lua reads it as no visit
                    record_jump({
                        time = os.time(),
                        target = entry,
                        from = from or "\t\t",
                        -- an earlier jump may still be changing the active tab
                        shown = active == true and #jumps == 0,
                    })
                    files.write(NAV .. "position", tostring(target))
                    -- watcher.lua only follows tab changes in this session, and
                    -- compares the file whole, so no newline
                    files.write(NAV .. "current", label .. "\t" .. session_id)
                    hosts.show_session(ctx, host, session_id, window_id)
                    return
                end
            end
            target = target + step
        end
    end
end

layers.action("`>-", "nav_back", "Go Back (tab history)", nav(1))
layers.action("`>=", "nav_forward", "Go Forward (tab history)", nav(-1))
