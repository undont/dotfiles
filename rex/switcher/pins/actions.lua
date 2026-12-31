-- going to a pinned session, and saving pins for a switcher on any host: a block can't
-- write another host's files, and an action runs on the host it's sent to

local constants = require("switcher.constants")
local hosts = require("switcher.hosts")
local layers = require("switcher.layers")
local saved = require("switcher.pins.saved")

local M = {}

---@param label string
---@return boolean
local function is_connected(label)
    for _, each in ipairs(rex.servers()) do
        if each == label then
            return true
        end
    end
    return false
end

---@param ctx rex.Context
---@param slot string
local function go(ctx, slot)
    local pins = saved.read()
    local pin = pins[slot]
    if not pin then
        return
    end
    local host = pin.host ~= constants.THIS_MACHINE and pin.host or nil
    if host and not is_connected(host) then
        rex.log("warn", "switcher: pin " .. slot .. ": not connected to " .. host)
        return
    end
    local list, err = hosts.call(ctx, host, "session.list", {})
    local session = list and saved.find(list.sessions or {}, pin)
    if not session then
        rex.log("warn", "switcher: pin " .. slot .. ": " .. tostring(err or "no session called " .. pin.label))
        return
    end
    if session.session_id ~= pin.session or session.label ~= pin.label then
        pins[slot] = { host = pin.host, session = session.session_id, label = session.label }
        saved.save(pins)
    end
    hosts.show_session(ctx, host, session.session_id)
end

rex.action({
    name = "go_to_pinned_session",
    title = "Go to Pinned Session",
    args = { slot = "string" },
    run = function(ctx, args)
        local pressed = layers.pressed_block(ctx)
        if pressed and pressed.creator_name == constants.PLUGIN then
            rex.call("block.method", {
                session_id = ctx.session_id,
                block_id = ctx.block_id,
                creator = constants.PLUGIN,
                method = "close",
                args = {},
            })
        elseif pressed and pressed.label == constants.PICKER_LABEL then
            return
        end
        go(ctx, args.slot)
    end,
})

rex.action({
    name = "switcher_save_pins",
    title = "Save Pinned Sessions (for the switcher)",
    args = { pins = "any" },
    run = function(_, args)
        saved.save(args.pins)
    end,
})

---@param prefix string the keys before the number
function M.bind(prefix)
    for slot = 1, saved.SLOTS do
        rex.bind(prefix .. slot, "go_to_pinned_session", { slot = tostring(slot) })
    end
end

return M
