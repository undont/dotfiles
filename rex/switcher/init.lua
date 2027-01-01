-- the switcher's config: which views it has, their keys and its colours. an action
-- opens it (block.lua) in a floating layer over the session, on whichever host that
-- is, so each host needs the plugin

local constants = require("switcher.constants")
local extra = require("switcher.projects.extra")
local focus = require("switcher.focus")
local hosts = require("switcher.hosts")
local layers = require("switcher.layers")
local saved_pins = require("switcher.pins.saved")
local server = require("switcher.server")

local M = {}

local BOUNDS = { 0.05, 0.05, 0.9, 0.9 }

-- in the order they're in without a config
local VIEWS = {
    { name = "sessions", action = "switch_session", title = "Switch Session" },
    { name = "blocks", action = "switch_block", title = "Switch Block" },
    { name = "agents", action = "switch_agent", title = "Switch Agent" },
    { name = "nvim", action = "switch_nvim", title = "Switch Nvim" },
    { name = "processes", action = "switch_process", title = "Switch Process" },
}

---@class switcher.ViewConfig
---@field [1] "sessions"|"blocks"|"agents"|"nvim"|"processes"
---@field key? string|string[]

---@class switcher.Colours hex, or rex's own theme for one left out
---@field highlight? string the selected row; the default is a dark grey, so a light theme needs one
---@field cyan? string the art's, with the other two
---@field purple? string
---@field green? string

---@class switcher.Config
---@field views? switcher.ViewConfig[] the ones to have, in order; all of them, without keys, when nil
---@field colours? fun(): switcher.Colours called each time the switcher opens
---@field pin_prefix? string the keys before the number that goes to a pinned session, such as "`>"
---@field project_dirs? table extra dirs N offers, `~` allowed: list entries on every host, a table under a rex label on that one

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

-- each host's extra dirs, by the name the switcher has for it
---@param ctx rex.Context
---@param home string
---@param others string[]
---@param listed table
---@return table<string, string[]>
local function project_dirs(ctx, home, others, listed)
    local by_host = {}
    for _, host in ipairs({ home, unpack(others) }) do
        by_host[host] = extra.on(ctx, host ~= constants.THIS_MACHINE and host or nil, listed)
    end
    return by_host
end

---@param ctx rex.Context
---@param window rex.Window
---@param view string the one it starts on
---@param names string[]
---@param config switcher.Config
local function open(ctx, window, view, names, config)
    local home, others = ctx.server or constants.THIS_MACHINE, hosts.others(ctx)
    local layer = layers.open_in(ctx, window, constants.PLUGIN .. ".switcher", BOUNDS, {
        view = view,
        views = names,
        host = home,
        hosts = others,
        colours = config.colours and config.colours(),
        pins = saved_pins.read(),
        project_dirs = config.project_dirs and project_dirs(ctx, home, others, config.project_dirs),
    })
    if layer then
        hosts.start_hubs(ctx, others, layer.block_ids[1])
    end
end

-- hosts/remotes.lua calls this. rex.after can't be used here: a timer can't call client.perform
rex.action({
    name = "switcher_show_moved_tab",
    title = "Show a Moved Tab (for the switcher)",
    args = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        from = "string",
        switcher = "string",
        switcher_session = "string",
    },
    run = function(_, args)
        local closed, err = rex.call("block.close", { session_id = args.switcher_session, block_id = args.switcher })
        if not closed then
            error("block.close: " .. tostring(err), 0)
        end
        -- before the wait in select_new, when another picker can open over the tab
        rex.call("session.focus_block", { session_id = args.session, block_id = args.block })
        focus.select_new(args.client, args.session, args.window, args.block)
        -- after the app has left it
        server.destroy_if_empty(rex, args.from)
    end,
})

---@param config? switcher.Config
function M.setup(config)
    config = config or {}
    local names = {}
    for i, view in ipairs(enabled_views(config.views or all_views())) do
        names[i] = view.name
        layers.action(view.key, view.action, view.title, function(ctx)
            local pressed, window = layers.pressed_block(ctx)
            if not pressed or not window then
                return
            end
            if pressed.creator_name == constants.PLUGIN then
                show_or_close(ctx, view.name)
            elseif pressed.label ~= constants.PICKER_LABEL then
                open(ctx, window, view.name, names, config)
            end
        end)
        if view.name == "processes" then
            require("switcher.processes.actions")
        elseif view.name == "sessions" then
            require("switcher.projects.actions")
            local pins = require("switcher.pins.actions")
            if config.pin_prefix then
                pins.bind(config.pin_prefix)
            end
        end
    end
    rex.plugin({ name = constants.PLUGIN, module = "switcher.block" })
end

return M
