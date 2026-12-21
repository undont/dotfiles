-- browser-style back/forward through visited tabs on any host, from the history
-- do/recent.lua keeps on the machine running the app. runs inside the action, as
-- the app then makes the calls to other hosts over the connections it has open

local cache = require("cache")
local hosts = require("hosts")
local layers = require("layers")

local MAX_JUMPS = 20

hosts.start_recent()

-- "time<tab>host<tab>session" lines, which recent.lua reads to tell a jump's
-- events from a visit
---@param host string
---@param session_id string
local function record_jump(host, session_id)
    local jumps = cache.read_lines("nav/jumps")
    table.insert(jumps, os.time() .. "\t" .. host .. "\t" .. session_id)
    while #jumps > MAX_JUMPS do
        table.remove(jumps, 1)
    end
    cache.write_lines("nav/jumps", jumps)
end

---@param ctx rex.Context
---@param host? string
---@param session_id string
---@param window_id string
---@return boolean
local function tab_exists(ctx, host, session_id, window_id)
    -- a view is refused on a session that isn't attached
    local attached = hosts.call(ctx, host, "session.attach", { session_id = session_id })
    for _, window in ipairs(attached and attached.view.windows or {}) do
        if window.window_id == window_id then
            return true
        end
    end
    return false
end

-- step through the history, oldest first, skipping tabs that have closed and
-- hosts that don't answer; positions count back from the newest entry
---@param step integer
---@return fun(ctx: rex.Context)
local function nav(step)
    return function(ctx)
        local entries = cache.read_lines("nav/history")
        local target = (tonumber(cache.read_lines("nav/position")[1]) or 0) + step
        local down = {}
        while target >= 0 and target < #entries do
            local label, session_id, window_id = entries[#entries - target]:match("^([^\t]*)\t([^\t]*)\t(.*)$")
            if label and not down[label] then
                local host = label ~= "" and label or nil
                local answered, exists = pcall(tab_exists, ctx, host, session_id, window_id)
                down[label] = not answered
                if answered and exists then
                    -- written before the jump, so recent.lua reads it as no visit
                    record_jump(label, session_id)
                    cache.write_lines("nav/position", { tostring(target) })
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
