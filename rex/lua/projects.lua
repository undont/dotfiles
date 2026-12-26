-- new session with one shell in a project dir, picked in the palette: cmd+; on
-- the session's host, cmd+' on another one. a host is its rex.servers() label,
-- or nil for the machine running this config

local constants = require("switcher.constants")
local dirs = require("switcher.projects.dirs")
local hosts = require("switcher.hosts")
local layers = require("switcher.layers")

local M = {
    -- local.lua's project_dirs, set by init.lua: extra dirs offered as they are,
    -- `~` allowed. list entries are every host's, a table under a rex label is
    -- that host's. this machine's label is the app's
    extra_dirs = {},
}

local THIS_MACHINE = "this machine"

---@param ctx rex.Context
---@param host? string
---@param method string
---@param args table
---@return table
local function call(ctx, host, method, args)
    local result, err = hosts.call(ctx, host, method, args)
    return result or error((host or THIS_MACHINE) .. ": " .. tostring(err))
end

-- lists through any terminal on the host; nil when it has none
---@param host string
---@return projects.Lister?
local function remote_lister(host)
    local server = rex.server(host)

    local function list(terminal, dir)
        local args = { session_id = terminal.session_id, block_id = terminal.block_id, path = dir }
        return assert(server.block.call(constants.TERMINAL, "list_dir", args))
    end

    local function find_terminal()
        for _, session in ipairs(assert(server.call("session.list", {})).sessions) do
            -- block calls are refused on a session that isn't attached
            local attached = server.session.attach({ session_id = session.session_id })
            for _, window in ipairs(attached and attached.view.windows or {}) do
                for _, layer in ipairs(window.layers) do
                    for _, block in ipairs(layer.blocks) do
                        if block.creator_name == constants.TERMINAL then
                            return { session_id = session.session_id, block_id = block.block_id }
                        end
                    end
                end
            end
        end
    end

    local terminal = find_terminal()
    if not terminal then
        return nil
    end
    return {
        home = list(terminal, "~").home,
        children = function(dir)
            local names = {}
            for _, entry in ipairs(list(terminal, dir).entries or {}) do
                if not entry.symlink and entry.name:sub(1, 1) ~= "." then
                    table.insert(names, entry.name)
                end
            end
            return names
        end,
    }
end

-- dirs to offer, and the project each worktree belongs to
---@param ctx rex.Context
---@param host? string
---@param lister projects.Lister
---@return string[], table<string, string>
local function project_dirs(ctx, host, lister)
    local extra = {}
    for _, listed in ipairs({ M.extra_dirs, M.extra_dirs[host or hosts.client_label(ctx.client_id)] or {} }) do
        for _, dir in ipairs(dirs.expand(listed, lister.home)) do
            table.insert(extra, dir)
        end
    end
    local roots
    if not host then
        roots = os.getenv("PROJECT_DIRS")
    end
    return dirs.list(lister, roots, extra)
end

---@param ctx rex.Context
---@param host? string
---@param label? string
---@param cwd? string the home directory when nil
local function create(ctx, host, label, cwd)
    local window = { layout = { block = { flavor = constants.SHELL, options = { cwd = cwd } } } }
    local created = call(ctx, host, "session.create", { label = label, initial_windows = { window } })
    hosts.show_session(ctx, host, created.session_id)
end

-- the project's session, created when there is none
---@param ctx rex.Context
---@param host? string
---@param dir string
local function open(ctx, host, dir)
    local label = dir:match("([^/]+)$")
    for _, session in ipairs(call(ctx, host, "session.list", {}).sessions) do
        if session.label == label then
            hosts.show_session(ctx, host, session.session_id)
            return
        end
    end
    create(ctx, host, label, dir)
end

---@param ctx rex.Context
---@param host? string
local function new_session(ctx, host)
    local lister = dirs.local_lister()
    if host then
        lister = remote_lister(host)
    end
    if not lister then
        create(ctx, host)
        return
    end
    local items = {}
    local found, owner = project_dirs(ctx, host, lister)
    -- before the dir in another host's recorded picks
    local prefix = host and host .. ":" or ""
    for _, dir in ipairs(dirs.by_recency(found, prefix)) do
        local path = dir
        if dir:sub(1, #lister.home + 1) == lister.home .. "/" then
            path = "~" .. dir:sub(#lister.home + 1)
        end
        local subtitle = owner[dir] and ("worktree of " .. owner[dir] .. "  " .. path) or path
        table.insert(items, { id = dir, title = dir:match("([^/]+)$"), subtitle = subtitle })
    end
    local title = "New session on " .. (host or THIS_MACHINE)
    local dir = rex.ui.pick({ title = title, placeholder = "Filter projects", items = items })
    if dir then
        dirs.record(prefix .. dir)
        open(ctx, host, dir)
    end
end

-- labels of the hosts the session isn't on
---@param current? string
---@return string[]
local function other_hosts(current)
    local labels = {}
    if current then
        table.insert(labels, THIS_MACHINE)
    end
    for _, label in ipairs(rex.servers()) do
        if label ~= current then
            table.insert(labels, label)
        end
    end
    return labels
end

---@param ctx rex.Context
---@return boolean
local function in_picker(ctx)
    local pressed = layers.pressed_block(ctx)
    return not pressed or pressed.label == constants.PICKER_LABEL
end

layers.action(nil, "new_project_session", "New Session in Project…", function(ctx)
    if not in_picker(ctx) then
        new_session(ctx, ctx.server)
    end
end)

layers.action(nil, "new_project_session_other_host", "New Session in Project on Another Host…", function(ctx)
    if in_picker(ctx) then
        return
    end
    local labels = other_hosts(ctx.server)
    local label = labels[1]
    if #labels > 1 then
        label = rex.ui.pick({ title = "New session on", placeholder = "Filter hosts", items = labels })
    end
    if not label then
        return
    end
    if label == THIS_MACHINE then
        new_session(ctx, nil)
    else
        new_session(ctx, label)
    end
end)

return M
