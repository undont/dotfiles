-- running rex against a host: the app's rex binary, background `rex do` runs
-- on the session's host, the recent.lua watcher, and the app's client label

local common = require("common")

local M = {}

-- the machine running the app, where other hosts go by their label
M.THIS_MACHINE = "this mac"

local do_scripts = os.getenv("HOME") .. "/.config/rex/do/"
local rex_bin = common.REX_BIN

-- run a script in the background. the server's PATH has no homebrew (no jq, and
-- /usr/bin/env bash finds bash 3.2), so the user's login shell loads it, as
-- popup shells do. the server's environment may not set SHELL, and on linux
-- the shell can live outside /bin (linuxbrew's zsh)
local LOGIN_SHELL = 's=${SHELL:-$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7)}; '
    .. "exec \"${s:-/bin/zsh}\" -lc 'exec \"$@\"' sh \"$@\""

---@param argv string[]
local function run_script(argv)
    local command = { "/bin/sh", "-c", LOGIN_SHELL, "sh" }
    for _, arg in ipairs(argv) do
        table.insert(command, arg)
    end
    rex.exec.start(command, { detach = true })
end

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
    local result, err = rex.exec({ rex_bin, "--timeout", "3s", "api", "call", method, json })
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

-- run pick.lua with KEY=VALUE args in the background, against the session's
-- host when it isn't this one. the server's PATH has no rex, so it's called by
-- its installed path
---@param args string[]
---@param server? string ctx.server
function M.run_pick(args, server)
    local command = { rex_bin, "--timeout", "3s" }
    if server then
        table.insert(command, "-S")
        table.insert(command, server)
    end
    table.insert(command, "do")
    table.insert(command, do_scripts .. "pick.lua")
    for _, arg in ipairs(args) do
        table.insert(command, arg)
    end
    run_script(command)
end

-- the hosts the app is connected to besides the session's own, this machine first
---@param ctx rex.Context
---@return string[]
function M.others(ctx)
    local labels = {}
    if ctx.server then
        table.insert(labels, M.THIS_MACHINE)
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
            rex_bin,
            "do",
            "--all",
            os.getenv("HOME") .. "/.config/rex/plugins/hub.lua",
            "host=" .. label,
            "seat=" .. (ctx.server or M.THIS_MACHINE),
            "session=" .. ctx.session_id,
            "block=" .. block_id,
            "client=" .. ctx.client_id,
        }, { detach = true, stdout = false, stderr = false })
    end
end

-- copy to this machine for a scrollback list on the session's host
---@param ctx rex.Context
---@param block_id string the list's
function M.start_copies(ctx, block_id)
    rex.exec.start({
        rex_bin,
        "do",
        os.getenv("HOME") .. "/.config/rex/plugins/copies.lua",
        "host=" .. ctx.server,
        "session=" .. ctx.session_id,
        "block=" .. block_id,
    }, { detach = true, stdout = false, stderr = false })
end

-- start the recent.lua watcher unless one is running, so a config reload
-- doesn't start a second; it starts the other hosts' watchers itself, since
-- rex.servers() is empty while the config loads. only on the machine running
-- the app, which keeps the history. rex's own path has a space in it, so the
-- match is on the arguments
function M.start_recent()
    if not common.HAS_APP then
        return
    end
    local running = rex.exec({ "/usr/bin/pgrep", "-f", "do --all .*/rex/do/recent\\.lua rex=" })
    if running and running.ok then
        return
    end
    rex.exec.start(
        { rex_bin, "do", "--all", do_scripts .. "recent.lua", "rex=" .. rex_bin },
        { detach = true, stdout = false, stderr = false }
    )
end

return M
