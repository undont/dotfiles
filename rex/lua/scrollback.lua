-- opens the list of URLs or paths in the focused pane's scrollback
-- (plugins/scrollback.lua)

local hosts = require("hosts")
local layers = require("layers")

local BOUNDS = { 0.15, 0.15, 0.7, 0.7 }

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
