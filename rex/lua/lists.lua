-- opens the lists that aren't switcher views: the URLs or paths in the focused
-- pane's scrollback (plugins/scrollback.lua), the themes (plugins/themes.lua) and
-- the launchers (plugins/launchers.lua)

local common = require("common")
local hosts = require("hosts")
local layers = require("layers")

local BOUNDS = { 0.15, 0.15, 0.7, 0.7 }
local THEME_BOUNDS = { 0.25, 0.15, 0.5, 0.7 }
local LAUNCHER_BOUNDS = { 0.2, 0.15, 0.6, 0.7 }

---@param key string
---@param name string
---@param title string
---@param kind "urls"|"paths"
local function open_on(key, name, title, kind)
    layers.action(key, name, title, function(ctx)
        local remote = ctx.server ~= nil
        local layer = layers.open_block(ctx, "scrollback", BOUNDS, { kind = kind, remote = remote })
        if layer and remote then
            hosts.start_copies(ctx, layer.block_ids[1])
        end
    end)
end

open_on("`>u", "open_url", "Open URL from Scrollback", "urls")
open_on("`>e", "copy_path", "Copy Path from Scrollback", "paths")

-- plugins/themes.lua calls this
rex.action({
    name = "run_theme_switch",
    title = "Switch Theme by Name (for the theme list)",
    args = { name = "string" },
    run = function(_, args)
        rex.exec.start(common.repo_script("scripts/theme-switch", args.name, "--quiet"), { detach = true })
    end,
})

layers.action("`>t", "switch_theme", "Switch Theme", function(ctx)
    layers.open_block(ctx, "themes", THEME_BOUNDS)
end)

rex.action({
    name = "open_launcher",
    title = "Launch Session",
    run = function(ctx)
        layers.open_block(ctx, "launchers", LAUNCHER_BOUNDS)
    end,
})
