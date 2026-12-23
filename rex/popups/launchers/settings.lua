-- the two project roots, which ~/.zshrc sets

local commands = require("popups.commands")
local data = require("popups.launchers.data")
local folders = require("popups.launchers.folders")
local prompt = require("switcher.ui.prompt")
local screens = require("popups.launchers.screens")

local M = {}

---@param self table
function M.show(self)
    screens.after_message(self, "Loading…", function()
        local output, err = data.query({}, "folders")
        if not output then
            prompt.notice(self, "Settings", err)
            return
        end
        local values, choices = {}, {}
        for _, root in ipairs(rex.json.decode(output).roots) do
            values[root.name] = root.path
            local shown = root.path ~= "" and root.path or "not set"
            table.insert(choices, { id = root.name, text = root.name .. "  " .. shown })
        end
        local function choose()
            prompt.choose(self, "Settings", choices, function(name)
                local function ask(value)
                    prompt.input(self, name, value, function(typed)
                        local function again()
                            ask(typed)
                        end
                        folders.with_folder(self, typed, function(folder)
                            local script = commands.repo_script("launchers/bin/settings.sh", "--set", name, folder)
                            local set = rex.exec(script)
                            if set and set.ok then
                                local where = name .. " is now " .. folder .. ". Shells already open keep the old one."
                                prompt.notice(self, "Settings", where)
                            else
                                prompt.notice(self, "Settings", data.without_colour(set and set.stderr or "failed"), again)
                            end
                        end, again)
                    end, choose)
                end
                ask(values[name])
            end)
        end
        choose()
    end)
end

return M
