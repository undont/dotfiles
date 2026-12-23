-- loads the parts of the config. keys for rex's own actions are in lua/keymaps.lua; the
-- rest are bound where their action is defined, or passed to setup here

local config_dir = os.getenv("HOME") .. "/.config/rex"
-- block plugins load as FOLDER.NAME, in an environment of their own
package.path = config_dir .. "/lua/?.lua;" .. config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path

---@return table
local function load_local()
    local path = config_dir .. "/local.lua"
    if not rex.fs.exists(path) then
        return {}
    end
    return dofile(path) or {}
end

require("keymaps")
require("actions")
require("marks")
require("app-actions")
require("resume")
require("popups")
require("history").setup({
    watcher = true,
    keys = { back = "`>-", forward = "`>=" },
})
local projects = require("projects")

-- after the keys above, so its own win
local overrides = load_local()

projects.extra_dirs = overrides.project_dirs or {}

require("switcher").setup({
    views = overrides.switcher_views or {
        { "sessions", key = { "`>s", "cmd+j" } },
        { "tabs", key = { "`>f", "cmd+k" } },
        { "agents", key = { "`>a", "cmd+l" } },
        { "nvim", key = { "`>n", "cmd+;" } },
        { "processes", key = { "`>shift+p", "cmd+'" } },
    },
    colours = require("theme").read,
})

-- every terminal's font size, not only the focused one's
rex.bind("cmd+=", "client.setting.terminal.typography.size", { increase = 1 })
rex.bind("cmd+-", "client.setting.terminal.typography.size", { decrease = 1 })
rex.bind("cmd+0", "client.setting.terminal.typography.size", { value = overrides.font_size or 17 })
