-- a copy of the tab holding a block beside it: same layout, directories and
-- scrollback, and the copy becomes the active tab
-- run with: rex do duplicate-tab.lua session=ID block=ID client=ID

package.path = rex.fs.script_dir():gsub("/do$", "") .. "/?.lua;" .. package.path

local snapshots = require("do.snapshots")
local server = require("switcher.server")

local session, block = tostring(rex.args.session), tostring(rex.args.block)

---@return rex.Window?
local function tab()
    local view = server.attach(rex, session)
    for _, window in ipairs(view and view.windows or {}) do
        for _, layer in ipairs(window.layers) do
            for _, candidate in ipairs(layer.blocks) do
                if candidate.block_id == block then
                    return window
                end
            end
        end
    end
end

-- the app's client on this server: the one the action passed, but an action run
-- on another host passes that host's id, so else the app showing the session, or
-- any app
---@param client string
---@param session_id string
---@return string
local function client_for(client, session_id)
    local list = rex.call("client.list", {})
    local any
    for _, candidate in ipairs(list and list.clients or {}) do
        if candidate.client_id == client then
            return client
        end
        if candidate.info and candidate.info.kind == "app" then
            any = any or candidate.client_id
        end
    end
    for _, candidate in ipairs(list and list.clients or {}) do
        for _, id in ipairs(candidate.info and candidate.info.kind == "app" and candidate.session_ids or {}) do
            if id == session_id then
                return candidate.client_id
            end
        end
    end
    return any or client
end

-- show a session's window in the app that ran an action. the app ignores the
-- server-side focus of a new window, so it's told
---@param client string
---@param session_id string
---@param window_id string
local function show_in_client(client, session_id, window_id)
    local args = { session_id = session_id, window_id = window_id }
    local request = { client_id = client_for(client, session_id), action = "session.select", args = args }
    rex.call("client.perform", request)
end

local window = tab()
if not window then
    return
end
local new = snapshots.windows(session, { window })[1]
new.session_id = session
new.focus = true
local created = rex.session.new_window(new)
show_in_client(tostring(rex.args.client), session, created.window_id)
