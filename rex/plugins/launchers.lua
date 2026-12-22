-- the launcher: pick a launcher, then one of its running sessions or a folder when
-- it needs one. launchers/bin/ has the data and builds the sessions, on the host
-- this is on. lua/lists.lua opens it in a floating layer

local common = require("common")
local focus = require("plugins.focus")
local frames = require("plugins.frames")
local logo = require("plugins.logo")
local picklist = require("plugins.picklist")
local prompt = require("plugins.prompt")
local theme = require("plugins.theme")

---@class launchers.Launcher: picklist.Item
---@field name string
---@field source "user"|"system"
---@field session string empty for a launcher that needs a folder
---@field instance string "prompt" asks for a new session's suffix
---@field description string

---@class launchers.Screen
---@field list? table picklist's state, while another screen is over this one
---@field look picklist.Look
---@field keys table<string, fun(self: table, item?: picklist.Item)>
---@field needs_no_row? table<string, boolean>

local style = rex.tui.style
local TITLE, WARNING = style({ fg = 2, bold = true }), style({ fg = 3 })
local RUNNING = style({ fg = 2 })("●")
local MOVES = {
    { key = "j/k", label = "move" },
    { key = "g/G", label = "top/bottom" },
    { key = "d/u", label = "half page" },
}

---@param self table
---@return launchers.Screen
local function screen(self)
    return self.cache.screens[#self.cache.screens]
end

---@param self table
---@param new launchers.Screen
local function push(self, new)
    if screen(self) then
        screen(self).list = self.cache.list
    end
    table.insert(self.cache.screens, new)
    picklist.create(self)
end

---@param self table
local function back(self)
    table.remove(self.cache.screens)
    if screen(self) then
        self.cache.list = screen(self).list
    else
        focus.back(self)
    end
end

-- shows a message, then runs something that blocks
---@param self table
---@param message string
---@param run fun()
local function after_message(self, message, run)
    self.cache.message = message
    self:after(0, function()
        run()
        self.cache.message = nil
        if not self.cache.closed then
            self:redraw()
        end
    end)
end

---@param env string[] NAME=value
---@param ... string query.sh's arguments
---@return string? output, string? err
local function query(env, ...)
    local command = { "/usr/bin/env", unpack(env) }
    for _, arg in ipairs(common.repo_script("launchers/bin/query.sh", ...)) do
        table.insert(command, arg)
    end
    local result, err = rex.exec(command)
    if not result then
        return nil, tostring(err)
    end
    if not result.ok then
        return nil, (result.stderr:gsub("\27%[[%d;]*m", ""))
    end
    return result.stdout
end

-- builds the launcher's session and shows it
---@param self table
---@param launcher launchers.Launcher
---@param folder? string
---@param session? string its name, when not the launcher's or the folder's own
local function launch(self, launcher, folder, session)
    after_message(self, "Starting " .. (session or launcher.name) .. "…", function()
        local env = { "LAUNCHER_BACKEND=rex", "PICK_CLIENT=" .. self.options.client }
        if session then
            table.insert(env, "SESSION_NAME=" .. session)
        end
        -- before the app moves on, as in focus.jump
        focus.origin(self)
        local _, err = query(env, "launch", launcher.name, folder)
        if err then
            rex.call("session.focus_block", { session_id = self.options.session, block_id = self.id })
            prompt.notice(self, "Can't start " .. launcher.name, err)
        else
            focus.close(self)
        end
    end)
end

-- the running sessions called base, or base and a suffix
---@param base string
---@return picklist.Item[]
local function running(base)
    local items = {}
    for _, session in ipairs(common.sessions()) do
        local label = session.label or ""
        local is_instance = label:sub(1, #base + 1) == base .. "-" and #label > #base + 1
        if label == base or is_instance then
            table.insert(items, { text = label, session = session.session_id })
        end
    end
    return items
end

---@param items picklist.Item[]
---@param text string
---@return boolean
local function has(items, text)
    for _, item in ipairs(items) do
        if item.text == text then
            return true
        end
    end
    return false
end

-- its running sessions, and n for another
---@param self table
---@param launcher launchers.Launcher
---@param base string
---@param folder? string
local function show_running(self, launcher, base, folder)
    local sessions = running(base)
    local number = 2
    while has(sessions, base .. "-" .. number) do
        number = number + 1
    end
    local function another(suffix)
        launch(self, launcher, folder, base .. "-" .. suffix:gsub("[^%w_-]", "-"))
    end
    local function new()
        if not folder and launcher.instance ~= "prompt" then
            another(tostring(number))
            return
        end
        prompt.input(self, "New session: " .. base .. "-", folder and tostring(number) or "", function(suffix)
            if suffix ~= "" then
                another(suffix)
            end
        end)
    end
    local function go(_, item)
        focus.jump(self, item.session)
    end
    push(self, {
        look = {
            heading = {
                { TITLE(launcher.name) },
                { frames.DIM(launcher.description) },
                { WARNING("Already running") },
            },
            columns = { { width = 1 }, {} },
            cells = function(item)
                return { RUNNING, item.text }
            end,
            moves = MOVES,
            hints = { { key = "space/enter", label = "go to" }, { key = "n", label = "new" } },
        },
        keys = { enter = go, space = go, n = new },
        needs_no_row = { n = true },
    })
    picklist.set(self, sessions)
end

-- the session launch.sh names after a folder (sanitise_session_name)
---@param folder string
---@return string
local function session_name(folder)
    return (folder:match("([^/]*)/*$"):gsub("[^%w_-]", "-"):gsub("%-+$", ""))
end

---@param self table
---@param launcher launchers.Launcher
---@param folder string one that exists
local function open_folder(self, launcher, folder)
    local base = session_name(folder)
    if has(running(base), base) then
        show_running(self, launcher, base, folder)
    else
        launch(self, launcher, folder)
    end
end

-- a pasted path can have its spaces and ~ escaped
---@param self table
---@param launcher launchers.Launcher
---@param text string
---@param again? fun() where a cancelled prompt goes, the list when nil
local function open_typed(self, launcher, text, again)
    local path = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\([ ~])", "%1"):gsub("^~", os.getenv("HOME"))
    if path:sub(1, 1) ~= "/" then
        prompt.notice(self, "Open a folder", "Type a full path, or one starting with ~/.", again)
        return
    end
    local found = rex.exec({ "/bin/sh", "-c", 'cd "$1" 2>/dev/null && pwd', "sh", path })
    if found and found.ok then
        open_folder(self, launcher, (found.stdout:gsub("\n$", "")))
        return
    end
    prompt.confirm(self, "Create folder", "There's no " .. path .. ". Create it?", function()
        local made = rex.exec({ "/bin/mkdir", "-p", path })
        if made and made.ok then
            open_folder(self, launcher, path)
        else
            prompt.notice(self, "Create folder", made and made.stderr or "mkdir failed", again)
        end
    end, again)
end

---@param self table
---@param launcher launchers.Launcher
---@param roots { name: string, path: string }[]
local function new_folder(self, launcher, roots)
    local choices = {}
    for _, root in ipairs(roots) do
        table.insert(choices, { id = root.path, text = root.name .. "  " .. root.path })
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
local function show_folders(self, launcher)
    local roots = {}
    local heading = { { TITLE(launcher.name) }, { frames.DIM(launcher.description) } }
    local function open(_, item)
        open_typed(self, launcher, item and item.text or self.cache.list.query.text)
    end
    push(self, {
        look = {
            heading = heading,
            columns = { {} },
            cells = function(item)
                return { item.text }
            end,
            moves = MOVES,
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
    after_message(self, "Loading…", function()
        local output, err = query({}, "folders")
        if not output then
            prompt.notice(self, "Folders", err)
            return
        end
        local found = rex.json.decode(output)
        roots = found.roots
        local items = {}
        for _, folder in ipairs(found.folders) do
            table.insert(items, { text = folder })
        end
        if #items == 0 then
            local dirs = found.project_dirs ~= "" and found.project_dirs or "not set"
            table.insert(heading, { WARNING("No project folders found. PROJECT_DIRS: " .. dirs) })
        end
        picklist.set(self, items)
    end)
end

-- reads the launchers again, with the same one selected
---@param self table
local function load(self)
    local selected = picklist.selected(self)
    local output, err = query({}, "list")
    if not output then
        prompt.notice(self, "Launchers", err)
        return
    end
    local items = rex.json.decode(output)
    for _, item in ipairs(items) do
        item.text = item.name .. " " .. item.description
    end
    picklist.set(self, items, function(item)
        return selected ~= nil and item.name == selected.name
    end)
end

local function run(self, launcher)
    if launcher.session == "" then
        show_folders(self, launcher)
    elseif #running(launcher.session) > 0 then
        show_running(self, launcher, launcher.session)
    else
        launch(self, launcher)
    end
end

local function delete(self, launcher)
    local title = "Delete launcher"
    if launcher.source ~= "user" then
        prompt.notice(self, title, "'" .. launcher.name .. "' is part of the dotfiles repo.")
        return
    end
    prompt.confirm(self, title, "Delete launcher '" .. launcher.name .. "'?", function()
        local result = rex.exec(common.repo_script("launchers/bin/delete.sh", launcher.name, "--yes"))
        if not result or not result.ok then
            prompt.notice(self, title, result and result.stderr or "It couldn't be deleted.")
            return
        end
        after_message(self, "Loading…", function()
            load(self)
        end)
    end)
end

rex.block_type({
    name = "com.dotfiles.switcher.launchers",
    title = "Launchers",
    options = { client = "string", session = "string", window = "string", block = "string" },
    create = function(self)
        self.cache.colours = theme.read()
        self.cache.screens = {}
        push(self, {
            look = {
                art = logo.rex(self.cache.colours),
                columns = { { max_width = 24 }, {}, { max_width = 8 } },
                cells = function(launcher)
                    local source = frames.DIM("(" .. launcher.source .. ")")
                    return { launcher.name, frames.DIM(launcher.description), source }
                end,
                moves = MOVES,
                hints = { { key = "space/enter", label = "start" }, { key = "x", label = "delete" } },
            },
            keys = { enter = run, space = run, x = delete },
        })
        after_message(self, "Loading…", function()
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
            local top = screen(self)
            picklist.key(self, ev, top.keys, back, top.needs_no_row)
        end
        if not self.cache.closed then
            self:redraw()
        end
    end,
    draw = function(self, frame)
        -- rex can draw before create returns
        if not self.cache.list or not screen(self) then
            return
        end
        local look = screen(self).look
        look.message = self.cache.message
        picklist.draw(self, frame, look)
        if self.cache.prompt then
            prompt.draw(frame, self.cache.prompt, style({ bg = self.cache.colours.highlight, bold = true }))
        end
    end,
})
