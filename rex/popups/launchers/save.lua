-- saving the session the launcher was opened over as a launcher

local data = require("popups.launchers.data")
local frames = require("switcher.ui.frames")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local screens = require("popups.launchers.screens")
local server = require("switcher.server")

local M = {}

---@alias launchers.Reload fun(self: table, name?: string) reads the list again and selects name

---@class launchers.Capture
---@field rows string
---@field session string
---@field name string the one to offer
---@field dir string
---@field worktrees string
---@field windows { name: string, commands: string[] }[]
---@field notes string[]

---@param self table
---@param capture launchers.Capture
---@param name string
---@param reload launchers.Reload
local function write(self, capture, name, reload)
    screens.after_message(self, "Saving " .. name .. "…", function()
        local _, err = data.query({ stdin = capture.rows }, "save", name)
        if err then
            prompt.notice(self, "Can't save " .. name, err)
            return
        end
        while #self.cache.screens > 1 do
            screens.back(self)
        end
        reload(self, name)
    end)
end

-- what saving over a launcher changes in its file
---@param self table
---@param capture launchers.Capture
---@param found { name: string, changes: string[], backup: string }
---@param again fun()
---@param reload launchers.Reload
local function show_changes(self, capture, found, again, reload)
    local function save()
        write(self, capture, found.name, reload)
    end
    screens.push(self, {
        look = {
            heading = {
                { screens.TITLE("Save over '" .. found.name .. "'?") },
                { frames.DIM("Its folder, worktrees, description, instance setting and comments stay.") },
                { frames.DIM("The original is copied to " .. found.backup .. ".") },
            },
            columns = { {} },
            cells = function(item)
                return { item.text }
            end,
            moves = screens.MOVES,
            hints = { { key = "y/space/enter", label = "save" } },
        },
        keys = { enter = save, space = save, y = save },
        needs_no_row = { enter = true, space = true, y = true },
        cancelled = again,
    })
    local items = {}
    for _, change in ipairs(#found.changes > 0 and found.changes or { "Nothing in the file changes." }) do
        table.insert(items, { text = change })
    end
    picklist.set(self, items)
end

---@param self table
---@param capture launchers.Capture
---@param value string
---@param reload launchers.Reload
local function ask_save_name(self, capture, value, reload)
    prompt.input(self, "Save '" .. capture.session .. "' as", value, function(typed)
        local function again()
            ask_save_name(self, capture, typed, reload)
        end
        screens.after_message(self, "Checking…", function()
            local output, err = data.query({ stdin = capture.rows }, "check", typed == "" and " " or typed)
            local found = output and rex.json.decode(output)
            if not found then
                prompt.notice(self, "Save", err, again)
            elseif found.name == "" then
                prompt.notice(self, "Save", "Type a name with letters or numbers.", again)
            elseif found.state == "builtin" then
                prompt.notice(self, "Save", "'" .. found.name .. "' is part of the dotfiles repo.", again)
            elseif found.state == "update" then
                show_changes(self, capture, found, again, reload)
            else
                write(self, capture, found.name, reload)
            end
        end)
    end)
end

-- what the session this was opened over would be saved as
---@param self table
---@param reload launchers.Reload
function M.show(self, reload)
    screens.after_message(self, "Reading the session…", function()
        local env = { "LAUNCHER_BACKEND=rex", "PICK_ORIGIN_BLOCK=" .. self.options.block }
        local label = server.session_label(rex, self.options.session) or ""
        local output, err = data.query({ env = env }, "capture", label)
        if not output then
            prompt.notice(self, "Can't read the session", err)
            return
        end
        local capture = rex.json.decode(output)
        local heading = {
            { screens.TITLE("Save session '" .. capture.session .. "' as a launcher") },
            { frames.DIM("folder  "), capture.dir },
        }
        if capture.worktrees ~= "" then
            table.insert(heading, { frames.DIM("worktrees  "), capture.worktrees })
        end
        for _, note in ipairs(capture.notes) do
            table.insert(heading, { screens.WARNING(note) })
        end
        local function name_it()
            ask_save_name(self, capture, capture.name, reload)
        end
        screens.push(self, {
            look = {
                heading = heading,
                columns = { { max_width = 24 }, {} },
                cells = function(item)
                    return { item.name, item.commands }
                end,
                moves = screens.MOVES,
                hints = { { key = "space/enter", label = "name it and save" } },
            },
            keys = { enter = name_it, space = name_it },
        })
        local items = {}
        for _, window in ipairs(capture.windows) do
            local programs = {}
            for i, command in ipairs(window.commands) do
                programs[i] = command ~= "" and command or "shell"
            end
            local text = table.concat(programs, " · ")
            table.insert(items, { text = window.name .. " " .. text, name = window.name, commands = text })
        end
        picklist.set(self, items)
    end)
end

return M
