-- the config of the tab history: whether watcher.lua records it, and the keys that
-- step back and forward through it

local constants = require("switcher.constants")
local layers = require("switcher.layers")
local nav = require("history.nav")
local watchers = require("history.watchers")

local M = {}

---@class history.Config
---@field watcher? boolean true when nil. it also logs the visits behind the switcher's recent order
---@field keys? { back?: string, forward?: string }

-- the log goes too, or the switcher would keep sorting by it
local function turn_off()
    watchers.stop_all()
    os.remove(constants.RECENT)
end

---@param config? history.Config
function M.setup(config)
    config = config or {}
    local keys = config.keys or {}
    if config.watcher == false then
        rex.after(0, turn_off)
        if next(keys) then
            rex.log("warn", "history: back and forward need the watcher, so their keys aren't bound")
        end
        return
    end
    -- only the machine running the app keeps the history
    if constants.HAS_APP then
        -- not while the file loads, which 'rex config check' does too
        rex.after(0, watchers.start_home)
        rex.action({ name = "reload_watcher", title = "Reload Tab History Watcher", run = watchers.restart })
    end
    layers.action(keys.back, "nav_back", "Go Back (tab history)", nav.step(1))
    layers.action(keys.forward, "nav_forward", "Go Forward (tab history)", nav.step(-1))
end

return M
