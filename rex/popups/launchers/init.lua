-- the launcher: pick a launcher, then one of its running sessions or a folder when
-- it needs one. launchers/bin/ has the data and builds the sessions, on the host
-- this is on. popups/init.lua opens it in a floating layer

local PLUGIN = require("popups.plugin")
local commands = require("popups.commands")
local data = require("popups.launchers.data")
local edit = require("popups.launchers.edit")
local folders = require("popups.launchers.folders")
local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local save = require("popups.launchers.save")
local screens = require("popups.launchers.screens")
local server = require("switcher.server")
local sessions = require("popups.launchers.sessions")
local settings = require("popups.launchers.settings")

---@class launchers.Launcher: picklist.Item
---@field name string
---@field source "user"|"system"
---@field session string empty for a launcher that needs a folder
---@field instance string "prompt" asks for a new session's suffix
---@field description string
---@field path? string its file, when it's a user one
---@field problem? string what's wrong with the file

local style = rex.tui.style

-- reads the launchers again
---@param self table
---@param name? string the one to select, the selected one when nil
local function load(self, name)
    local selected = picklist.selected(self)
    name = name or selected and selected.name
    local output, err = data.query({}, "list")
    if not output then
        prompt.notice(self, "Launchers", err)
        return
    end
    local items = rex.json.decode(output)
    for _, item in ipairs(items) do
        item.text = item.name .. " " .. item.description
    end
    picklist.set(self, items, function(item)
        return item.name == name
    end)
end

---@param self table
---@param launcher launchers.Launcher
local function run(self, launcher)
    if launcher.problem then
        prompt.notice(self, "Can't start " .. launcher.name, launcher.problem .. ". e opens its file.")
    elseif launcher.session == "" then
        folders.show(self, launcher)
    elseif #sessions.running(launcher.session) > 0 then
        sessions.show(self, launcher, launcher.session)
    else
        sessions.launch(self, launcher)
    end
end

---@param self table
---@param launcher launchers.Launcher
local function delete(self, launcher)
    local title = "Delete launcher"
    if launcher.source ~= "user" then
        prompt.notice(self, title, "'" .. launcher.name .. "' is part of the dotfiles repo.")
        return
    end
    prompt.confirm(self, "Delete launcher '" .. launcher.name .. "'?", function()
        local result = rex.exec(commands.repo_script("launchers/bin/delete.sh", launcher.name, "--yes"))
        if not result or not result.ok then
            prompt.notice(self, title, result and result.stderr or "It couldn't be deleted.")
            return
        end
        screens.after_message(self, "Loading…", function()
            load(self)
        end)
    end)
end

---@param self table
local function save_session(self)
    save.show(self, load)
end

rex.block_type({
    name = PLUGIN .. ".launchers",
    title = "Launchers",
    options = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        colours = "any",
        extra_dirs = "any",
    },
    create = function(self)
        self:set_title("Launchers")
        self.cache.colours = self.options.colours
        self.cache.screens = {}
        -- rex only changes a session it's attached to
        server.attach(rex, self.options.session)
        screens.push(self, {
            options = { ranked = true },
            look = {
                art = logo.rex(self.cache.colours),
                columns = { { max_width = 24 }, {}, { max_width = 8 } },
                cells = function(launcher)
                    local source = frames.DIM("(" .. launcher.source .. ")")
                    local about = launcher.problem and screens.WARNING(launcher.problem) or frames.DIM(launcher.description)
                    return { launcher.name, about, source }
                end,
                moves = screens.MOVES,
                hints = {
                    { key = "space/enter", label = "start" },
                    { key = "n", label = "new" },
                    { key = "s", label = "save" },
                    { key = "e", label = "edit" },
                    { key = "D", label = "duplicate" },
                    { key = "x", label = "delete" },
                    { key = "S", label = "settings" },
                },
            },
            keys = {
                enter = run,
                space = run,
                n = edit.new,
                s = save_session,
                e = edit.edit,
                D = edit.duplicate,
                x = delete,
                S = settings.show,
            },
            needs_no_row = { n = true, s = true, S = true },
        })
        screens.after_message(self, "Loading…", function()
            load(self)
        end)
    end,
    key = function(self, ev)
        -- a message is up while something blocks
        if not self.cache.list or self.cache.message then
            return
        end
        if self.cache.prompt then
            prompt.key(self, ev)
        else
            local top = screens.top(self)
            picklist.key(self, ev, top.keys, function()
                screens.back(self)
                if top.cancelled then
                    top.cancelled()
                end
            end, top.needs_no_row)
        end
        if not self.cache.closed then
            self:redraw()
        end
    end,
    draw = function(self, frame)
        -- rex can draw before create returns
        if not self.cache.list or not screens.top(self) then
            return
        end
        local look = screens.top(self).look
        look.message = self.cache.message
        picklist.draw(self, frame, look)
        if self.cache.prompt then
            prompt.draw(frame, self.cache.prompt, style({ bg = self.cache.colours.highlight, bold = true }))
        end
    end,
})
