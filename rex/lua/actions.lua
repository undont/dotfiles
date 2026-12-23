-- custom actions and their keys: duplicate tab, and the kill prompts

local layers = require("switcher.layers")
local commands = require("popups.commands")
local constants = require("switcher.constants")
local action = layers.action

-- a copy of the current tab: layout, directories and scrollback. it runs against
-- the session's host
action("alt+shift+d", "duplicate_tab", "Duplicate Tab", function(ctx)
    if not ctx.block_id or layers.is_picker(ctx.block_id) then
        return
    end
    local command = { constants.REX_BIN, "--timeout", "3s" }
    if ctx.server then
        table.insert(command, "-S")
        table.insert(command, ctx.server)
    end
    for _, arg in ipairs({
        "do",
        constants.ROOT .. "/do/duplicate-tab.lua",
        "client=" .. ctx.client_id,
        "session=" .. ctx.session_id,
        "block=" .. ctx.block_id,
    }) do
        table.insert(command, arg)
    end
    rex.exec.start(commands.login_command(command), { detach = true })
end)

-- kills ask first (popups/confirm.lua)
local CONFIRM = { 0.35, 0.43, 0.3, 0.14 }

---@param kind "session"|"tab"
local function confirm_kill(kind)
    return function(ctx)
        layers.open_block(ctx, "confirm", CONFIRM, { kind = kind })
    end
end

action("alt+q", "kill_session", "Kill Session…", confirm_kill("session"))
action("alt+x", "kill_tab", "Kill Tab…", confirm_kill("tab"))
