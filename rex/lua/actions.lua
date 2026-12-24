-- custom actions and their keys: the kill prompts

local PLUGIN = require("popups.plugin")
local layers = require("switcher.layers")
local action = layers.action

-- kills ask first (popups/confirm.lua)
local CONFIRM = { 0.35, 0.43, 0.3, 0.14 }

---@param kind "session"|"tab"|"pane"
local function confirm_kill(kind)
    return function(ctx)
        layers.open_block(ctx, PLUGIN .. ".confirm", CONFIRM, { kind = kind })
    end
end

action("alt+q", "kill_session", "Kill Session…", confirm_kill("session"))
action("alt+x", "kill_tab", "Kill Tab…", confirm_kill("tab"))
action("alt+s", "kill_pane", "Kill Pane…", confirm_kill("pane"))
