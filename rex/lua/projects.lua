-- new session with one shell in a project dir, picked in the palette: cmd+; on
-- the session's host, cmd+' on another one. a host is its rex.servers() label,
-- or nil for the machine running this config

local constants = require("switcher.constants")
local files = require("switcher.files")
local hosts = require("switcher.hosts")
local layers = require("switcher.layers")

local M = {
    -- local.lua's project_dirs, set by init.lua: extra dirs offered as they are,
    -- `~` allowed. list entries are every host's, a table under a rex label is
    -- that host's. this machine's label is the app's
    extra_dirs = {},
}

local HOME = os.getenv("HOME")
-- picked dirs' keys, most recent first
local MRU = constants.CACHE .. "/project-mru"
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

---@class projects.Lister
---@field home string
---@field children fun(dir: string): string[] names of the visible subdirectories

---@return projects.Lister
local function local_lister()
    return {
        home = HOME,
        children = function(dir)
            local names = {}
            for _, entry in ipairs(rex.fs.list(dir) or {}) do
                if entry.kind == "directory" and not entry.link and entry.name:sub(1, 1) ~= "." then
                    table.insert(names, entry.name)
                end
            end
            return names
        end,
    }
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

-- dirs to offer, plus the project each worktree belongs to: the children of a
-- `<project>-worktrees` dir are worktrees of <project>
---@param ctx rex.Context
---@param host? string
---@param lister projects.Lister
---@return string[], table<string, string>
local function project_dirs(ctx, host, lister)
    local roots = lister.home .. "/code:" .. lister.home .. "/playground"
    if not host then
        roots = os.getenv("PROJECT_DIRS") or roots
    end
    local dirs, owner, seen = {}, {}, {}
    local function add(dir)
        if not seen[dir] then
            seen[dir] = true
            table.insert(dirs, dir)
        end
    end
    local function add_extra(extra)
        for _, dir in ipairs(extra) do
            local path = dir:gsub("/+$", "")
            if path:sub(1, 1) == "~" then
                path = lister.home .. path:sub(2)
            end
            add(path)
        end
    end
    local label = host or hosts.client_label(ctx.client_id)
    add_extra(M.extra_dirs)
    add_extra(M.extra_dirs[label] or {})
    for root in roots:gmatch("[^:]+") do
        for _, name in ipairs(lister.children(root)) do
            local dir = root .. "/" .. name
            add(dir)
            local project = name:match("^(.+)%-worktrees$")
            if project then
                for _, tree in ipairs(lister.children(dir)) do
                    owner[dir .. "/" .. tree] = project
                    add(dir .. "/" .. tree)
                end
            end
        end
    end
    return dirs, owner
end

-- a dir's line in the MRU file
---@param host? string
---@param dir string
---@return string
local function mru_key(host, dir)
    return host and (host .. ":" .. dir) or dir
end

---@param key string
local function record(key)
    local lines = { key }
    for _, picked in ipairs(files.read_lines(MRU)) do
        if picked ~= key then
            table.insert(lines, picked)
        end
    end
    files.write(MRU, table.concat(lines, "\n") .. "\n")
end

---@param host? string
---@param dirs string[]
---@return string[]
local function by_recency(host, dirs)
    local rank = {}
    for i, key in ipairs(files.read_lines(MRU)) do
        rank[key] = i
    end
    table.sort(dirs, function(a, b)
        local ra, rb = rank[mru_key(host, a)], rank[mru_key(host, b)]
        if ra and rb then
            return ra < rb
        end
        if ra or rb then
            return ra ~= nil
        end
        return a < b
    end)
    return dirs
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
    local lister = local_lister()
    if host then
        lister = remote_lister(host)
    end
    if not lister then
        create(ctx, host)
        return
    end
    local items = {}
    local dirs, owner = project_dirs(ctx, host, lister)
    for _, dir in ipairs(by_recency(host, dirs)) do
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
        record(mru_key(host, dir))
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
