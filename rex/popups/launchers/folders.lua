-- the folders a launcher can start in, and a typed or new one

local data = require("popups.launchers.data")
local dirs = require("switcher.projects.dirs")
local frames = require("switcher.ui.frames")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local screens = require("popups.launchers.screens")
local sessions = require("popups.launchers.sessions")

local M = {}

-- the full path of a typed folder, which it offers to create. a pasted path can
-- have its spaces and ~ escaped
---@param self table
---@param text string
---@param run fun(folder: string)
---@param again? fun() where a cancelled prompt goes, the list when nil
function M.with_folder(self, text, run, again)
    local path = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\([ ~])", "%1"):gsub("^~", os.getenv("HOME"))
    if path:sub(1, 1) ~= "/" then
        prompt.notice(self, "Folder", "Type a full path, or one starting with ~/.", again)
        return
    end
    local found = rex.exec({ "/bin/sh", "-c", 'cd "$1" 2>/dev/null && pwd', "sh", path })
    if found and found.ok then
        run((found.stdout:gsub("\n$", "")))
        return
    end
    prompt.confirm(self, "There's no " .. path .. ". Create it?", function()
        local made, err = rex.fs.mkdir(path)
        if made then
            run(path)
        else
            prompt.notice(self, "Create folder", tostring(err), again)
        end
    end, again)
end

---@param self table
---@param launcher launchers.Launcher
---@param text string
---@param again? fun()
local function open_typed(self, launcher, text, again)
    M.with_folder(self, text, function(folder)
        sessions.open_folder(self, launcher, folder)
    end, again)
end

---@param self table
---@param launcher launchers.Launcher
---@param roots { name: string, path: string }[]
local function new_folder(self, launcher, roots)
    local choices = {}
    for _, root in ipairs(roots) do
        if root.path ~= "" then
            table.insert(choices, { id = root.path, text = root.name .. "  " .. root.path })
        end
    end
    table.insert(choices, { id = "", text = "Anywhere" })
    local ask_where
    local function ask_name(root, value)
        local title = root == "" and "Folder's full path" or "New folder in " .. root
        prompt.input(self, title, value, function(name)
            if name ~= "" then
                open_typed(self, launcher, root == "" and name or root .. "/" .. name, function()
                    ask_name(root, name)
                end)
            end
        end, ask_where)
    end
    function ask_where()
        prompt.choose(self, "New folder in", choices, function(root)
            ask_name(root, "")
        end)
    end
    ask_where()
end

---@param self table
---@param launcher launchers.Launcher
function M.show(self, launcher)
    local roots = {}
    local heading = { { screens.TITLE(launcher.name) }, { frames.DIM(launcher.description) } }
    local function open(_, item)
        open_typed(self, launcher, item and item.text or self.cache.list.query.text)
    end
    screens.push(self, {
        options = { ranked = true, typed_paths = true },
        look = {
            heading = heading,
            columns = { {} },
            cells = function(item)
                return { item.text }
            end,
            moves = screens.MOVES,
            hints = { { key = "space/enter", label = "open" }, { key = "n", label = "new folder" } },
            search_label = "search or type a path",
        },
        keys = {
            enter = open,
            space = open,
            n = function()
                new_folder(self, launcher, roots)
            end,
        },
        needs_no_row = { enter = true, n = true },
    })
    screens.after_message(self, "Loading…", function()
        local output, err = data.query({}, "roots")
        if not output then
            prompt.notice(self, "Folders", err)
            return
        end
        roots = rex.json.decode(output)
        local reply, failed = rex.call("client.action", {
            action = "switcher_list_project_dirs",
            args = { extra = self.options.extra_dirs },
        })
        if not reply then
            prompt.notice(self, "Folders", tostring(failed))
            return
        end
        local home, items = reply.result.home, {}
        for i, dir in ipairs(reply.result.dirs or {}) do
            items[i] = { text = dirs.short(dir, home), name = dir:match("[^/]*$") }
        end
        if #items == 0 then
            table.insert(heading, { screens.WARNING("No project folders found. PROJECT_DIRS sets where to look.") })
        end
        picklist.set(self, items)
    end)
end

return M
