-- this host's project dirs, for a switcher on any host: a block can't read another
-- host's files, and an action runs on the host it's sent to

local dirs = require("switcher.projects.dirs")

local MARK = "project-dirs="

local roots

-- PROJECT_DIRS as the user's shell sets it, since the server may have started without it
---@return string? nil when it isn't set
local function read_roots()
    local set = os.getenv("PROJECT_DIRS")
    if not set then
        local shell = os.getenv("SHELL") or "/bin/sh"
        -- +m: with job control, an interactive shell stops when it has no terminal
        local result = rex.exec({ shell, "+m", "-ic", 'printf "\\n' .. MARK .. '%s\\n" "$PROJECT_DIRS"' }, { timeout = 3 })
        set = result and result.stdout and result.stdout:match("\n" .. MARK .. "([^\n]*)")
    end
    return set ~= "" and set or nil
end

rex.action({
    name = "switcher_list_project_dirs",
    title = "List Project Dirs (for the switcher)",
    args = { extra = "any" },
    run = function(_, args)
        roots = roots or read_roots()
        local lister = dirs.local_lister()
        local extra = {}
        for _, dir in ipairs(dirs.expand(args.extra, lister.home)) do
            local info = rex.fs.stat(dir)
            if info and info.kind == "directory" then
                table.insert(extra, dir)
            end
        end
        return { home = lister.home, dirs = dirs.by_recency((dirs.list(lister, roots, extra))) }
    end,
})

rex.action({
    name = "switcher_record_project_dir",
    title = "Record a Picked Project Dir (for the switcher)",
    args = { dir = "string" },
    run = function(_, args)
        dirs.record(args.dir)
    end,
})
