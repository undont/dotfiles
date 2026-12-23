-- loads the parts of the config. keys for rex's own actions are in lua/keymaps.lua; the
-- rest are bound where their action is defined, or passed to setup here

local config_dir = os.getenv("HOME") .. "/.config/rex"
-- block plugins load as FOLDER.NAME, in an environment of their own
package.path = config_dir .. "/lua/?.lua;" .. config_dir .. "/?.lua;" .. config_dir .. "/?/init.lua;" .. package.path

---@return table
local function load_local()
    local path = config_dir .. "/local.lua"
    local file = io.open(path, "r")
    if not file then
        return {}
    end
    file:close()
    return dofile(path) or {}
end

require("keymaps")
require("marks")
require("app-actions")
require("resume")

-- both came with server 1.1.0
local plugins
if rex.plugin and rex.fs then
    plugins = require("block-plugins")
else
    rex.log("warn", "the pickers, kill prompts, tab history and project sessions need rex server 1.1.0")
end

-- after the keys above, so its own win
local overrides = load_local()

if plugins then
    plugins.setup(overrides)
end

-- every terminal's font size, not only the focused one's
rex.bind("cmd+=", "client.setting.terminal.typography.size", { increase = 1 })
rex.bind("cmd+-", "client.setting.terminal.typography.size", { decrease = 1 })
rex.bind("cmd+0", "client.setting.terminal.typography.size", { value = overrides.font_size or 17 })
