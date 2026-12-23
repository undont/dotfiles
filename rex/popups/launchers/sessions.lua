-- starting a launcher's session, or going to one that's running

local data = require("popups.launchers.data")
local focus = require("switcher.focus")
local frames = require("switcher.ui.frames")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local screens = require("popups.launchers.screens")
local server = require("switcher.server")

local M = {}

local RUNNING = rex.tui.style({ fg = 2 })("●")

-- builds the launcher's session and shows it
---@param self table
---@param launcher launchers.Launcher
---@param folder? string
---@param session? string its name, when not the launcher's or the folder's own
function M.launch(self, launcher, folder, session)
    screens.after_message(self, "Starting " .. (session or launcher.name) .. "…", function()
        local env = { "LAUNCHER_BACKEND=rex", "PICK_CLIENT=" .. self.options.client }
        if session then
            table.insert(env, "SESSION_NAME=" .. session)
        end
        -- before the app moves on, as in focus.jump
        focus.origin(self)
        local _, err = data.query({ env = env }, "launch", launcher.name, folder)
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
function M.running(base)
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
function M.show(self, launcher, base, folder)
    local sessions = M.running(base)
    local number = 2
    while has(sessions, base .. "-" .. number) do
        number = number + 1
    end
    local function another(suffix)
        M.launch(self, launcher, folder, base .. "-" .. suffix:gsub("[^%w_-]", "-"))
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
    screens.push(self, {
        look = {
            heading = {
                { screens.TITLE(launcher.name) },
                { frames.DIM(launcher.description) },
                { screens.WARNING("Already running") },
            },
            columns = { { width = 1 }, {} },
            cells = function(item)
                return { RUNNING, item.text }
            end,
            moves = screens.MOVES,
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

-- shows the folder's session when one is running
---@param self table
---@param launcher launchers.Launcher
---@param folder string one that exists
function M.open_folder(self, launcher, folder)
    local base = session_name(folder)
    if has(M.running(base), base) then
        M.show(self, launcher, base, folder)
    else
        M.launch(self, launcher, folder)
    end
end

return M
