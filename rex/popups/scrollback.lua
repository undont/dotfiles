-- a list of the URLs or file paths in the scrollback of the pane it was opened
-- over, newest first. init.lua opens it in a floating layer

local PLUGIN = require("popups.plugin")
local constants = require("switcher.constants")
local edit = require("popups.editor")
local focus = require("switcher.focus")
local picklist = require("popups.picklist")
local prompt = require("switcher.ui.prompt")
local server = require("switcher.server")

local COPIED_SECONDS = 0.6

-- runs on the pane's host and opens the url on the app's, forwarding a localhost one
---@param self table
---@param item picklist.Item
local function open_url(self, item)
    local result, err = rex.exec({ constants.REX_BIN, "-C", self.options.client, "open", item.text })
    if result and result.ok then
        focus.back(self)
    else
        prompt.notice(self, "Open URL", tostring(err or result.stderr))
    end
end

-- the clipboard is on the machine running the app. on another host,
-- copies.lua takes the text from there
local function copy(self, text)
    if self.options.remote then
        self.cache.copy = text
    else
        local _, err = rex.call("client.action", { action = "copy_text", args = { text = text } })
        if err then
            prompt.notice(self, "Copy", tostring(err))
            return
        end
    end
    self.cache.copied = true
    self:after(COPIED_SECONDS, function()
        focus.back(self)
    end)
end

---@param self table
---@param item picklist.Item
local function copy_url(self, item)
    copy(self, item.text)
end

---@param self table
---@param item paths.Item
local function copy_path(self, item)
    copy(self, item.path)
end

-- a relative path starts from the pane's directory now, which may not be the one it
-- was printed in
---@param self table
---@param item paths.Item
local function open_path(self, item)
    local path = item.path:gsub("^~", os.getenv("HOME"))
    if path:sub(1, 1) ~= "/" then
        local fg = server.foreground(rex, self.options.session, self.options.block)
        path = (fg and fg.cwd or os.getenv("HOME")) .. "/" .. path
    end
    if rex.fs.exists(path) then
        edit(self, path, item.line)
    else
        prompt.notice(self, "Open", "There's no " .. path .. ".")
    end
end

---@class scrollback.Kind
---@field find fun(lines: string[]): picklist.Item[] newest first
---@field title string
---@field none string
---@field keys table<string, fun(self: table, item: picklist.Item)>
---@field hints { key: string, label: string }[]

---@type table<string, scrollback.Kind>
local KINDS = {
    urls = {
        find = require("popups.urls").find,
        title = "URLs",
        none = "No URLs in this pane's scrollback.",
        keys = { enter = open_url, space = open_url, o = open_url, y = copy_url },
        hints = { { key = "o/space/enter", label = "open" }, { key = "y", label = "copy" } },
    },
    paths = {
        find = require("popups.paths").find,
        title = "Paths",
        none = "No paths in this pane's scrollback.",
        keys = { enter = open_path, space = open_path, o = open_path, y = copy_path },
        hints = { { key = "o/space/enter", label = "open" }, { key = "y", label = "copy" } },
    },
}

-- the pane's screen and scrollback, unwrapped
---@param pane { session: string, block: string }
---@return string[]
local function scrollback(pane)
    server.attach(rex, pane.session)
    local result = server.terminal(rex, pane.session, pane.block, "format", { format = "text", unwrap = true })
    local lines = {}
    for line in ((result and result.content or "") .. "\n"):gmatch("([^\n]*)\n") do
        table.insert(lines, line)
    end
    return lines
end

local function handle_key(self, ev)
    local cache = self.cache
    if not cache.list or cache.copied then
        return
    end
    if cache.prompt then
        prompt.key(self, ev)
        if not cache.prompt and #cache.list.items == 0 then
            focus.back(self)
        end
    else
        picklist.key(self, ev, KINDS[self.options.kind].keys, focus.back)
    end
    if not cache.closed then
        self:redraw()
    end
end

local function draw(self, frame)
    -- rex can draw before create returns
    if not self.cache.list then
        return
    end
    if self.cache.prompt then
        prompt.draw_centred(frame, self.cache.prompt)
        return
    end
    picklist.draw(self, frame, {
        columns = { {} },
        cells = function(item)
            return { item.text }
        end,
        moves = picklist.MOVES,
        hints = KINDS[self.options.kind].hints,
        message = self.cache.copied and "Copied" or nil,
    })
end

rex.block_type({
    name = PLUGIN .. ".scrollback",
    title = "Scrollback",
    options = {
        client = "string",
        session = "string",
        window = "string",
        block = "string",
        kind = "string",
        remote = "boolean",
        colours = "any",
    },
    create = function(self)
        local kind = KINDS[self.options.kind]
        self:set_title(kind.title)
        self.cache.colours = self.options.colours
        picklist.create(self)
        local items = kind.find(scrollback(self.options))
        picklist.set(self, items)
        if #items == 0 then
            prompt.notice(self, "", kind.none)
        end
    end,
    methods = {
        take_copy = {
            description = "Returns the text to copy on the machine running the app, once.",
            args = {},
            run = function(self)
                local text = self.cache.copy
                self.cache.copy = nil
                return { text = text }
            end,
        },
    },
    key = handle_key,
    draw = draw,
})
