-- opening a launcher's file in $EDITOR: its own, a new one or a copy

local commands = require("popups.commands")
local constants = require("switcher.constants")
local data = require("popups.launchers.data")
local focus = require("switcher.focus")
local prompt = require("switcher.ui.prompt")
local screens = require("popups.launchers.screens")
local server = require("switcher.server")

local M = {}

-- opens a launcher's file in a new tab, which closes with the editor
---@param self table
---@param path string
local function open_editor(self, path)
    local options = { command = commands.edit_command(path) }
    local created, err = rex.call("session.new_window", {
        session_id = self.options.session,
        window_label = path:match("[^/]*$"),
        layout = { block = { flavor = constants.SHELL, options = options } },
    })
    if created then
        focus.jump(self, self.options.session, created.window_id, created.block_ids[1])
    else
        prompt.notice(self, "Edit", tostring(err))
    end
end

---@param self table
---@param launcher launchers.Launcher
function M.edit(self, launcher)
    if launcher.path then
        open_editor(self, launcher.path)
    else
        local message = "'" .. launcher.name .. "' is part of the dotfiles repo. D makes a copy you can edit."
        prompt.notice(self, "Edit", message)
    end
end

-- asks for a name, then opens the file query.sh makes with it
---@param self table
---@param title string
---@param value string
---@param make fun(name: string): string?, string? the file's path, or an error
local function make_and_edit(self, title, value, make)
    prompt.input(self, title, value, function(name)
        screens.after_message(self, "Creating…", function()
            local path, err = make(name == "" and " " or name)
            if path then
                open_editor(self, path)
            else
                prompt.notice(self, title, err, function()
                    make_and_edit(self, title, name, make)
                end)
            end
        end)
    end)
end

---@param self table
function M.new(self)
    make_and_edit(self, "New launcher", "", function(name)
        local fg = server.foreground(rex, self.options.session, self.options.block)
        return data.query({}, "new", name, fg and fg.cwd or os.getenv("HOME"))
    end)
end

---@param self table
---@param launcher launchers.Launcher
function M.duplicate(self, launcher)
    make_and_edit(self, "Copy '" .. launcher.name .. "' as", launcher.name .. "-copy", function(name)
        return data.query({}, "copy", launcher.name, name)
    end)
end

return M
