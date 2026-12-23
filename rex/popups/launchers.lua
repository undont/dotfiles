-- the launcher: pick a launcher, then one of its running sessions or a folder when
-- it needs one. launchers/bin/ has the data and builds the sessions, on the host
-- this is on. init.lua opens it in a floating layer

local commands = require("popups.commands")
local constants = require("switcher.constants")
local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local logo = require("switcher.ui.logo")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local server = require("switcher.server")
local theme = require("switcher.theme")

---@class launchers.Launcher: picklist.Item
---@field name string
---@field source "user"|"system"
---@field session string empty for a launcher that needs a folder
---@field instance string "prompt" asks for a new session's suffix
---@field description string
---@field path? string its file, when it's a user one
---@field problem? string what's wrong with the file

---@class launchers.Screen
---@field list? table picklist's state, while another screen is over this one
---@field look picklist.Look
---@field keys table<string, fun(self: table, item?: picklist.Item)>
---@field needs_no_row? table<string, boolean>
---@field cancelled? fun() runs after q or esc leaves it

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

---@param text string
---@return string
local function without_colour(text)
    return (text:gsub("\27%[[%d;]*m", ""))
end

---@class launchers.Input
---@field env? string[] NAME=value
---@field stdin? string

---@param input launchers.Input
---@param ... string query.sh's arguments
---@return string? output, string? err
local function query(input, ...)
    local command = { "/usr/bin/env", unpack(input.env or {}) }
    for _, arg in ipairs(commands.repo_script("launchers/bin/query.sh", ...)) do
        table.insert(command, arg)
    end
    local result, err = rex.exec(command, { stdin = input.stdin })
    if not result then
        return nil, tostring(err)
    end
    if not result.ok then
        return nil, without_colour(result.stderr)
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
        local _, err = query({ env = env }, "launch", launcher.name, folder)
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
    for _, session in ipairs(server.sessions(rex)) do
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

-- the full path of a typed folder, which it offers to create. a pasted path can
-- have its spaces and ~ escaped
---@param self table
---@param text string
---@param run fun(folder: string)
---@param again? fun() where a cancelled prompt goes, the list when nil
local function with_folder(self, text, run, again)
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
    prompt.confirm(self, "Create folder", "There's no " .. path .. ". Create it?", function()
        local made = rex.exec({ "/bin/mkdir", "-p", path })
        if made and made.ok then
            run(path)
        else
            prompt.notice(self, "Create folder", made and made.stderr or "mkdir failed", again)
        end
    end, again)
end

---@param self table
---@param launcher launchers.Launcher
---@param text string
---@param again? fun()
local function open_typed(self, launcher, text, again)
    with_folder(self, text, function(folder)
        open_folder(self, launcher, folder)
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

-- reads the launchers again
---@param self table
---@param name? string the one to select, the selected one when nil
local function load(self, name)
    local selected = picklist.selected(self)
    name = name or selected and selected.name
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
        return item.name == name
    end)
end

local function run(self, launcher)
    if launcher.problem then
        prompt.notice(self, "Can't start " .. launcher.name, launcher.problem .. ". e opens its file.")
    elseif launcher.session == "" then
        show_folders(self, launcher)
    elseif #running(launcher.session) > 0 then
        show_running(self, launcher, launcher.session)
    else
        launch(self, launcher)
    end
end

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
local function write(self, capture, name)
    after_message(self, "Saving " .. name .. "…", function()
        local _, err = query({ stdin = capture.rows }, "save", name)
        if err then
            prompt.notice(self, "Can't save " .. name, err)
            return
        end
        while #self.cache.screens > 1 do
            back(self)
        end
        load(self, name)
    end)
end

-- what saving over a launcher changes in its file
---@param self table
---@param capture launchers.Capture
---@param found { name: string, changes: string[], backup: string }
---@param again fun()
local function show_changes(self, capture, found, again)
    local function save()
        write(self, capture, found.name)
    end
    push(self, {
        look = {
            heading = {
                { TITLE("Save over '" .. found.name .. "'?") },
                { frames.DIM("Its folder, worktrees, description, instance setting and comments stay.") },
                { frames.DIM("The original is copied to " .. found.backup .. ".") },
            },
            columns = { {} },
            cells = function(item)
                return { item.text }
            end,
            moves = MOVES,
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
local function ask_save_name(self, capture, value)
    prompt.input(self, "Save '" .. capture.session .. "' as", value, function(typed)
        local function again()
            ask_save_name(self, capture, typed)
        end
        after_message(self, "Checking…", function()
            local output, err = query({ stdin = capture.rows }, "check", typed == "" and " " or typed)
            local found = output and rex.json.decode(output)
            if not found then
                prompt.notice(self, "Save", err, again)
            elseif found.name == "" then
                prompt.notice(self, "Save", "Type a name with letters or numbers.", again)
            elseif found.state == "builtin" then
                prompt.notice(self, "Save", "'" .. found.name .. "' is part of the dotfiles repo.", again)
            elseif found.state == "update" then
                show_changes(self, capture, found, again)
            else
                write(self, capture, found.name)
            end
        end)
    end)
end

-- what the session this was opened over would be saved as
---@param self table
local function show_capture(self)
    after_message(self, "Reading the session…", function()
        local env = { "LAUNCHER_BACKEND=rex", "PICK_ORIGIN_BLOCK=" .. self.options.block }
        local label = server.session_label(rex, self.options.session) or ""
        local output, err = query({ env = env }, "capture", label)
        if not output then
            prompt.notice(self, "Can't read the session", err)
            return
        end
        local capture = rex.json.decode(output)
        local heading = {
            { TITLE("Save session '" .. capture.session .. "' as a launcher") },
            { frames.DIM("folder  "), capture.dir },
        }
        if capture.worktrees ~= "" then
            table.insert(heading, { frames.DIM("worktrees  "), capture.worktrees })
        end
        for _, note in ipairs(capture.notes) do
            table.insert(heading, { WARNING(note) })
        end
        local function name_it()
            ask_save_name(self, capture, capture.name)
        end
        push(self, {
            look = {
                heading = heading,
                columns = { { max_width = 24 }, {} },
                cells = function(item)
                    return { item.name, item.commands }
                end,
                moves = MOVES,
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

local function edit(self, launcher)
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
        after_message(self, "Creating…", function()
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

local function new(self)
    make_and_edit(self, "New launcher", "", function(name)
        local fg = server.foreground(rex, self.options.session, self.options.block)
        return query({}, "new", name, fg and fg.cwd or os.getenv("HOME"))
    end)
end

local function duplicate(self, launcher)
    make_and_edit(self, "Copy '" .. launcher.name .. "' as", launcher.name .. "-copy", function(name)
        return query({}, "copy", launcher.name, name)
    end)
end

-- the two project roots, which ~/.zshrc sets
---@param self table
local function show_settings(self)
    after_message(self, "Loading…", function()
        local output, err = query({}, "folders")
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
                        with_folder(self, typed, function(folder)
                            local script = commands.repo_script("launchers/bin/settings.sh", "--set", name, folder)
                            local set = rex.exec(script)
                            if set and set.ok then
                                local where = name .. " is now " .. folder .. ". Shells already open keep the old one."
                                prompt.notice(self, "Settings", where)
                            else
                                prompt.notice(self, "Settings", without_colour(set and set.stderr or "failed"), again)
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

local function delete(self, launcher)
    local title = "Delete launcher"
    if launcher.source ~= "user" then
        prompt.notice(self, title, "'" .. launcher.name .. "' is part of the dotfiles repo.")
        return
    end
    prompt.confirm(self, title, "Delete launcher '" .. launcher.name .. "'?", function()
        local result = rex.exec(commands.repo_script("launchers/bin/delete.sh", launcher.name, "--yes"))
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
    name = constants.PLUGIN .. ".launchers",
    title = "Launchers",
    options = { client = "string", session = "string", window = "string", block = "string" },
    create = function(self)
        self.cache.colours = theme.read()
        self.cache.screens = {}
        -- rex only changes a session it's attached to
        server.attach(rex, self.options.session)
        push(self, {
            look = {
                art = logo.rex(self.cache.colours),
                columns = { { max_width = 24 }, {}, { max_width = 8 } },
                cells = function(launcher)
                    local source = frames.DIM("(" .. launcher.source .. ")")
                    local about = launcher.problem and WARNING(launcher.problem) or frames.DIM(launcher.description)
                    return { launcher.name, about, source }
                end,
                moves = MOVES,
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
                n = new,
                s = show_capture,
                e = edit,
                ["shift+d"] = duplicate,
                x = delete,
                ["shift+s"] = show_settings,
            },
            needs_no_row = { n = true, s = true, ["shift+s"] = true },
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
            picklist.key(self, ev, top.keys, function()
                back(self)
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
