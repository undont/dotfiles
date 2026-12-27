-- the project dirs a session can start in, and the order they were last picked in

local constants = require("switcher.constants")
local files = require("switcher.files")

local M = {}

local MRU = constants.CACHE .. "/project-mru"

---@class projects.Lister
---@field home string
---@field children fun(dir: string): string[] names of the visible subdirectories

---@return projects.Lister
function M.local_lister()
    return {
        home = os.getenv("HOME"),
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

---@param dirs string[] `~` allowed
---@param home string
---@return string[]
function M.expand(dirs, home)
    local expanded = {}
    for i, dir in ipairs(dirs) do
        expanded[i] = dir:gsub("/+$", ""):gsub("^~", function()
            return home
        end)
    end
    return expanded
end

-- the extra dirs, then each root's children, plus the project each worktree belongs
-- to: the children of a `<project>-worktrees` dir are worktrees of <project>
---@param lister projects.Lister
---@param roots? string colon-separated, like PROJECT_DIRS; ~/code and ~/playground when nil
---@param extra string[] full paths
---@return string[] dirs, table<string, string> owner
function M.list(lister, roots, extra)
    roots = roots or lister.home .. "/code:" .. lister.home .. "/playground"
    local dirs, owner, seen = {}, {}, {}
    local function add(dir)
        if not seen[dir] then
            seen[dir] = true
            table.insert(dirs, dir)
        end
    end
    for _, dir in ipairs(extra) do
        add(dir)
    end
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

-- the same as launch.sh's (sanitise_session_name): tmux allows no dots, and the two
-- have to agree to find each other's sessions
---@param dir string
---@return string
function M.session_name(dir)
    return (dir:match("([^/]*)/*$"):gsub("[^%w_-]", "-"):gsub("^%-+", ""):gsub("%-+$", ""))
end

---@param dir string
---@param home string
---@return string path starting with ~ when it's in home
function M.short(dir, home)
    if dir:sub(1, #home + 1) ~= home .. "/" then
        return dir
    end
    return "~" .. dir:sub(#home + 1)
end

---@param key string
function M.record(key)
    local lines = { key }
    for _, picked in ipairs(files.read_lines(MRU)) do
        if picked ~= key then
            table.insert(lines, picked)
        end
    end
    files.write(MRU, table.concat(lines, "\n") .. "\n")
end

-- most recently picked first, then by name
---@param dirs string[]
---@param prefix? string what record's keys start with, before the dir
---@return string[]
function M.by_recency(dirs, prefix)
    prefix = prefix or ""
    local rank = {}
    for i, key in ipairs(files.read_lines(MRU)) do
        rank[key] = i
    end
    table.sort(dirs, function(a, b)
        local ra, rb = rank[prefix .. a], rank[prefix .. b]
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

return M
