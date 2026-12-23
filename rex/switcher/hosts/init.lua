-- the app and its other hosts, for an action: calls to a host's server, showing a
-- session there, and the hubs an open switcher reads them through

local constants = require("switcher.constants")

local M = {}

-- the label the app gave its client, which names the same app on every host
---@param client_id string
---@return string
function M.client_label(client_id)
    -- rex.client goes to this machine whichever host the session is on
    local list = rex.client.list({})
    for _, client in ipairs(list and list.clients or {}) do
        if client.client_id == client_id then
            return client.info and client.info.label or ""
        end
    end
    return ""
end

-- call a method on a host's server. over a session on another host, rex.call
-- goes to that host, so this machine's server is reached with the cli
---@param ctx rex.Context
---@param host? string a rex.servers() label, or nil for this machine
---@param method string
---@param args table
---@return table?, string?
function M.call(ctx, host, method, args)
    if host then
        return rex.server(host).call(method, args)
    end
    if not ctx.server then
        return rex.call(method, args)
    end
    local json = next(args) and rex.json.encode(args) or "{}"
    local result, err = rex.exec({ constants.REX_BIN, "--timeout", "3s", "api", "call", method, json })
    if not result then
        return nil, err
    end
    if not result.ok then
        return nil, result.stderr
    end
    return rex.json.decode(result.stdout)
end

-- the id a host's server gave the app that ran an action
---@param ctx rex.Context
---@param host string
---@return string?
function M.app_on(ctx, host)
    local label = M.client_label(ctx.client_id)
    local list = rex.server(host).call("client.list", {})
    for _, client in ipairs(list and list.clients or {}) do
        if client.info and client.info.kind == "app" and client.info.label == label then
            return client.client_id
        end
    end
end

-- show a session in the app that ran an action. the app looks the session up
-- on the server that asks, so the session's own server does
---@param ctx rex.Context
---@param host? string a rex.servers() label, or nil for this machine
---@param session_id string
---@param window_id? string
function M.show_session(ctx, host, session_id, window_id)
    local request = {
        client_id = ctx.client_id,
        action = "session.select",
        args = { session_id = session_id, window_id = window_id },
    }
    local shown, err
    if host then
        request.client_id = M.app_on(ctx, host)
        if not request.client_id then
            error("this app isn't connected to " .. host)
        end
        shown, err = rex.server(host).call("client.perform", request)
    else
        shown, err = rex.client.perform(request)
    end
    if not shown then
        error("session.select: " .. tostring(err))
    end
end

-- the hosts the app is connected to besides the session's own, this machine first
---@param ctx rex.Context
---@return string[]
function M.others(ctx)
    local labels = {}
    if ctx.server then
        table.insert(labels, constants.THIS_MACHINE)
    end
    for _, label in ipairs(rex.servers()) do
        if label ~= ctx.server then
            table.insert(labels, label)
        end
    end
    return labels
end

-- read other hosts for an open switcher, which may itself be on another host
---@param ctx rex.Context
---@param labels string[]
---@param block_id string the switcher's
function M.start_hubs(ctx, labels, block_id)
    for _, label in ipairs(labels) do
        rex.exec.start({
            constants.REX_BIN,
            "do",
            "--all",
            constants.ROOT .. "/switcher/hosts/hub.lua",
            "host=" .. label,
            "seat=" .. (ctx.server or constants.THIS_MACHINE),
            "session=" .. ctx.session_id,
            "block=" .. block_id,
            "client=" .. ctx.client_id,
        }, { detach = true, stdout = false, stderr = false })
    end
end

return M
