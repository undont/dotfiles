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
        if not ctx.block_id or layers.is_picker(ctx.block_id) then
            return
        end
        local labels = hosts.others(ctx)
        local client = ctx.client_id
        if ctx.server then
            client = hosts.app_on(ctx, ctx.server)
        end
        local layer, err = rex.session.new_layer({
            bounds = BOUNDS,
            focus = true,
            layout = rex.layout.block({
                flavor = "com.dotfiles.switcher.switcher",
                label = layers.PICKER_LABEL,
                options = {
                    client = client,
                    session = ctx.session_id,
                    window = layers.active_window().window_id,
                    block = ctx.block_id,
                    view = view,
                    host = ctx.server or hosts.THIS_MACHINE,
                    hosts = labels,
                },
            }),
        })
        if not layer then
            rex.log("warn", "switcher: " .. tostring(err))
            return
        end
        hosts.start_hubs(ctx, labels, layer.block_ids[1])
    end)
end

open_on("switch_session", "Switch Session", "sessions", "`>s")
open_on("switch_tab", "Switch Tab", "tabs", "`>f")
open_on("switch_agent", "Switch Agent", "agents", "`>a")
open_on("switch_nvim", "Switch Nvim", "nvim", "`>n")
open_on("switch_process", "Switch Process", "processes", "`>shift+p")
