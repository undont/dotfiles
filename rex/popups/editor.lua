-- opens a file in $EDITOR in a new tab, which closes with the editor

local commands = require("popups.commands")
local constants = require("switcher.constants")
local focus = require("switcher.focus")
local prompt = require("switcher.ui.prompt")

---@param self table
---@param path string absolute
---@param line? string
return function(self, path, line)
    local created, err = rex.call("session.new_window", {
        session_id = self.options.session,
        window_label = path:match("([^/]*)/*$"),
        layout = {
            block = { flavor = constants.SHELL, options = { command = commands.edit_command(path, line) } },
        },
    })
    if created then
        focus.jump_to_new(self, self.options.session, created.window_id, created.block_ids[1])
    else
        prompt.notice(self, "Edit", tostring(err))
    end
end
