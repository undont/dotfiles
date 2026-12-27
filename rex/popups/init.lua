-- opens the lists that aren't switcher views: the URLs or paths in the focused
-- pane's scrollback (scrollback.lua), the themes (themes.lua) and
-- the launchers (launchers/)

local PLUGIN = require("popups.plugin")
local commands = require("popups.commands")
local constants = require("switcher.constants")
local extra = require("switcher.projects.extra")
local layers = require("switcher.layers")
local theme = require("theme")
-- the launcher's folders come from its action
require("switcher.projects.actions")

local M = {
    -- local.lua's project_dirs, set by block-plugins.lua
    project_dirs = {},
}

local BOUNDS = { 0.15, 0.15, 0.7, 0.7 }
local THEME_BOUNDS = { 0.25, 0.15, 0.5, 0.7 }
local LAUNCHER_BOUNDS = { 0.2, 0.15, 0.6, 0.7 }

rex.plugin({ name = PLUGIN, module = "popups.blocks" })

-- copy to this machine for a scrollback list on the session's host
---@param ctx rex.Context
---@param block_id string the list's
local function start_copies(ctx, block_id)
    rex.exec.start({
        constants.REX_BIN,
        "do",
        constants.ROOT .. "/popups/copies.lua",
        "host=" .. ctx.server,
        "session=" .. ctx.session_id,
        "block=" .. block_id,
    }, { detach = true, stdout = false, stderr = false })
end

---@param key string
---@param name string
---@param title string
---@param kind "urls"|"paths"
local function open_on(key, name, title, kind)
    layers.action(key, name, title, function(ctx)
        local remote = ctx.server ~= nil
        local layer = layers.open_block(ctx, PLUGIN .. ".scrollback", BOUNDS, { kind = kind, remote = remote, colours = theme.read() })
        if layer and remote then
            start_copies(ctx, layer.block_ids[1])
        end
    end)
end

open_on("`>u", "open_url", "Open URL from Scrollback", "urls")
open_on("`>e", "open_path", "Open Path from Scrollback", "paths")

-- themes.lua calls this
rex.action({
    name = "run_theme_switch",
    title = "Switch Theme by Name (for the theme list)",
    args = { name = "string" },
    run = function(_, args)
        rex.exec.start(commands.repo_script("scripts/theme-switch", args.name, "--quiet"), { detach = true })
    end,
})

layers.action("`>t", "switch_theme", "Switch Theme", function(ctx)
    layers.open_block(ctx, PLUGIN .. ".themes", THEME_BOUNDS, { colours = theme.read() })
end)

layers.action("`>p", "open_launcher", "Launch Session", function(ctx)
    layers.open_block(ctx, PLUGIN .. ".launchers", LAUNCHER_BOUNDS, {
        colours = theme.read(),
        extra_dirs = extra.on(ctx, ctx.server, M.project_dirs),
    })
end)

return M
