-- the parts that need rex's block plugins: the pickers, kill prompts, tab history and
-- project sessions. init.lua loads this only on a server that has them

require("actions")
require("popups")
require("fingers")
require("history").setup({
    watcher = true,
    keys = { back = "`>-", forward = "`>=" },
})
local projects = require("projects")

local M = {}

---@param overrides table what local.lua returned
function M.setup(overrides)
    projects.extra_dirs = overrides.project_dirs or {}
    require("switcher").setup({
        views = overrides.switcher_views or {
            { "sessions", key = "`>s" },
            { "blocks", key = "`>f" },
            { "agents", key = "`>c" },
            { "nvim", key = "`>n" },
            { "processes", key = "`>shift+p" },
        },
        colours = require("theme").read,
        project_dirs = overrides.project_dirs,
    })
end

return M
