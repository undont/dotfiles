-- opens the switcher (plugins/switcher.lua) in a floating layer over the session,
-- on whichever host that is, so each host needs the plugin. it starts on its
-- session, tab, agent, nvim or process view

local hosts = require("hosts")
local layers = require("layers")

local BOUNDS = { 0.05, 0.05, 0.9, 0.9 }

rex.plugin({ name = "com.dotfiles.switcher", module = "plugins.switcher" })

---@param name string
---@param title string
---@param view "sessions"|"tabs"|"agents"|"nvim"|"processes"
---@param key string
local function open_on(name, title, view, key)
    layers.action(key, name, title, function(ctx)
        local others = hosts.others(ctx)
        local layer = layers.open_block(ctx, "switcher", BOUNDS, {
            view = view,
            host = ctx.server or hosts.THIS_MACHINE,
            hosts = others,
        })
        if layer then
            hosts.start_hubs(ctx, others, layer.block_ids[1])
        end
    end)
end

open_on("switch_session", "Switch Session", "sessions", "`>s")
open_on("switch_tab", "Switch Tab", "tabs", "`>f")
open_on("switch_agent", "Switch Agent", "agents", "`>a")
open_on("switch_nvim", "Switch Nvim", "nvim", "`>n")
open_on("switch_process", "Switch Process", "processes", "`>shift+p")
