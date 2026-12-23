-- the switcher's config: which views it has, their keys and its colours. an action
-- opens it (block.lua) in a floating layer over the session, on whichever host that
-- is, so each host needs the plugin

local constants = require("switcher.constants")
local hosts = require("switcher.hosts")
local layers = require("switcher.layers")

local M = {}

local BOUNDS = { 0.05, 0.05, 0.9, 0.9 }

-- in the order they're in without a config
local VIEWS = {
    { name = "sessions", action = "switch_session", title = "Switch Session" },
    { name = "tabs", action = "switch_tab", title = "Switch Tab" },
    { name = "agents", action = "switch_agent", title = "Switch Agent" },
    { name = "nvim", action = "switch_nvim", title = "Switch Nvim" },
    { name = "processes", action = "switch_process", title = "Switch Process" },
}

---@class switcher.ViewConfig
---@field [1] "sessions"|"tabs"|"agents"|"nvim"|"processes"
---@field key? string|string[]

---@class switcher.Colours hex, or rex's own theme for one left out
---@field highlight? string the selected row; the default is a dark grey, so a light theme needs one
---@field cyan? string the art's, with the other two
---@field purple? string
---@field green? string

---@class switcher.Config
---@field views? switcher.ViewConfig[] the ones to have, in order; all of them, without keys, when nil
---@field colours? fun(): switcher.Colours called each time the switcher opens

---@class switcher.EnabledView
---@field name string
---@field action string
---@field title string
---@field key? string|string[]

---@return switcher.ViewConfig[]
local function all_views()
    local views = {}
    for i, view in ipairs(VIEWS) do
        views[i] = { view.name }
    end
    return views
end

---@param name any
---@return table
local function find_view(name)
    local names = {}
    for i, view in ipairs(VIEWS) do
        if view.name == name then
            return view
        end
        names[i] = view.name
    end
    error(string.format("switcher: no view called '%s'. it can be %s", tostring(name), table.concat(names, ", ")), 0)
end

---@param views switcher.ViewConfig[]
---@return switcher.EnabledView[]
local function enabled_views(views)
    local enabled, seen = {}, {}
    for i, config in ipairs(views) do
        local view = find_view(config[1])
        if seen[view.name] then
            error("switcher: the " .. view.name .. " view is listed twice", 0)
        end
        seen[view.name] = true
        enabled[i] = { name = view.name, action = view.action, title = view.title, key = config.key }
    end
    return enabled
end

---@param ctx rex.Context
---@return boolean
local function in_switcher(ctx)
    if not ctx.block_id then
        return false
    end
    local described = rex.session.describe_block({ block_id = ctx.block_id })
    return described ~= nil and described.block.creator_name == constants.PLUGIN
end

---@param ctx rex.Context
---@param view string
local function show_or_close(ctx, view)
    local shown, err = rex.call("block.method", {
        session_id = ctx.session_id,
        block_id = ctx.block_id,
        creator = constants.PLUGIN,
        method = "show_or_close",
        args = { view = view },
    })
    if not shown then
        rex.log("warn", "switcher: show_or_close: " .. tostring(err))
    end
end

---@param ctx rex.Context
---@param view string the one it starts on
---@param names string[]
---@param colours? fun(): switcher.Colours
local function open(ctx, view, names, colours)
    local others = hosts.others(ctx)
    local layer = layers.open_block(ctx, constants.PLUGIN .. ".switcher", BOUNDS, {
        view = view,
        views = names,
        host = ctx.server or constants.THIS_MACHINE,
        hosts = others,
        colours = colours and colours(),
    })
    if layer then
        hosts.start_hubs(ctx, others, layer.block_ids[1])
    end
end

---@param config? switcher.Config
function M.setup(config)
    config = config or {}
    local names = {}
    for i, view in ipairs(enabled_views(config.views or all_views())) do
        names[i] = view.name
        layers.action(view.key, view.action, view.title, function(ctx)
            if in_switcher(ctx) then
                show_or_close(ctx, view.name)
            else
                open(ctx, view.name, names, config.colours)
            end
        end)
        if view.name == "processes" then
            require("switcher.processes.actions")
        end
    end
    rex.plugin({ name = constants.PLUGIN, module = "switcher.block" })
end

return M
